// coleco_sys.v : ColecoVision + SD-card cartridge loader ("EverDrive" style).
// clk = 21.6 MHz: dot = clk/4, CPU = clk/6 = 3.6 MHz (real 3.58),
// 228 CPU clocks per line. The HDMI raster (59.94 Hz) is the master: one tick
// every two HDMI lines (1372.8 clk), 262 per frame; the machine runs a line
// (1368 clk) and waits (run = 0) for the next tick. CPU: 3.581 MHz on average
// (real 3.580). The PSG and the SD port do not stop.
//
// Game mode memory map (as the console):
//   $0000-$1FFF BIOS (in the bitstream, BSRAM)
//   $6000-$7FFF 1 KB RAM, mirrored (BSRAM)
//   $8000-$FFFF cartridge (PSRAM die 0, byte address = CPU address)
//   anything else reads $FF
// Ports (a[7:5], as the console decodes them):
//   100 W keypad mode   101 VDP (a0 = 0 data, 1 control/status)
//   110 W joystick mode 111 W PSG, R controller (a1 = 0 first, 1 second)
// The VDP INT is the Z80 NMI.
//
// Menu mode (power-on, S2 or pin 86): $0000-$1FFF is the menu program (BSRAM),
// $8000-$BFFF the cartridge area (writes go to PSRAM), $C000-$FFFF the 8 KB
// work RAM, and these ports are added ($1x):
//   $10 W send SPI byte            R last byte received
//   $11 W bit 0 CS (1 = high), bit 1 fast clock     R bit 7 SPI / DMA busy
//   $12/13/14 W PSRAM byte address, low / mid / high
//   $15 W copy 512 SPI bytes to PSRAM die 0; the address increments
//   $17 R last byte, and sends FF (for INIR)
//   $18 W leave the menu: reset and run the game
// The menu uses the VDP and the controller ports like a game does.
module coleco_sys(
  input             clk,
  input             reset_in,
  input      [5:0]  pad1,       // active high: 0 U, 1 D, 2 L, 3 R, 4 button 1, 5 button 2
  input      [5:0]  pad2,
  input      [3:0]  key1,       // keypad code of controller 1 (F = none), as the port reads it
  input      [3:0]  key2,
  input             to_menu,
  output reg        menu,
  output            sd_active,
  output            sd_sck, sd_cmd, sd_cs,
  input             sd_dat0,
  // PSRAM ports: a change of t starts an access; word ready 5 clk later
  output reg        t0, t1, we0, we1,
  output reg [21:0] a0, a1,
  output reg [7:0]  d0, d1,
  input      [15:0] w0, w1,
  output     [15:0] sample,
  output            pix_we,
  output     [8:0]  pix_addr,
  output     [3:0]  pix_color,
  output            frame_t,
  input             line_t,     // HDMI: toggles at every tick
  input             line_f,     // HDMI: the tick is the frame one
  output            locked,
  output     [15:0] dbg_a,
  output     [7:0]  dbg_st,
  output     [7:0]  dbg_q
);
`include "rom_cfg.vh"
  reg [7:0] rcnt;
  reg  launch;
  wire reset = !rcnt[7];
  initial begin rcnt = 0; menu = 1; launch = 0; end
  always @(posedge clk) begin
    if (to_menu) menu <= 1; else if (launch) menu <= 0;
    if (reset_in || to_menu || launch) rcnt <= 0;
    else if (reset) rcnt <= rcnt + 1'b1;
  end

  reg [2:0] cdiv;
  initial cdiv = 0;
  wire       run;
  wire       ce = cdiv == 5 && run;
  always @(posedge clk) if (run) cdiv <= ce ? 3'd0 : cdiv + 1'b1;
  reg [2:0]  adiv;
  initial adiv = 0;
  wire       psg_ce = adiv == 5;
  always @(posedge clk) adiv <= psg_ce ? 3'd0 : adiv + 1'b1;
  reg [3:0]  lt;
  reg [1:0]  lf;
  initial begin lt = 0; lf = 0; end
  always @(posedge clk) begin lt <= {lt[2:0], line_t}; lf <= {lf[0], line_f}; end
  wire       line_go = lt[3] != lt[2];

  // --- CPU --------------------------------------------------------------------
  wire        m1_n, mrd_t1, mreq_n, iorq_n, rd_n, wr_n, vdp_int_n;
  wire [15:0] a;
  wire [7:0]  dout;
  wire [7:0]  din;
  wire        cpu_wait_n;
  T80sed u_cpu(.RESET_n(!reset), .CLK_n(clk), .CLKEN(ce), .WAIT_n(cpu_wait_n), .INT_n(1'b1),
    .NMI_n(vdp_int_n), .BUSRQ_n(1'b1), .M1_n(m1_n), .MRD_T1(mrd_t1), .MREQ_n(mreq_n), .IORQ_n(iorq_n),
    .RD_n(rd_n), .WR_n(wr_n), .RFSH_n(), .HALT_n(), .BUSAK_n(), .A(a), .DI(din), .DO(dout));

  // strobes last several clk: one pulse at the start of each
  reg  wr_d, rd_d;
  wire wr_p = !wr_n && wr_d, rd_p = !rd_n && rd_d;
  always @(posedge clk) begin wr_d <= wr_n; rd_d <= rd_n; end
  wire mem_w = wr_p && !mreq_n;
  wire io_w  = wr_p && !iorq_n, io_r = rd_p && !iorq_n;
  wire [2:0] ios = a[7:5];

  // Wait states of the real console (game mode only; the menu runs flat out):
  // one extra state on every M1 cycle (flip-flop U8A) and 32 CPU clocks after each PSG write.
  // Raster-timed games (Defender's sprite multiplexing) depend on this cycle count.
  reg        m1w;
  reg  [5:0] pw;
  initial begin m1w = 0; pw = 0; end
  always @(posedge clk) begin
    if (reset || m1_n) m1w <= 1'b0; else if (ce) m1w <= !m1w;
    if (reset) pw <= 6'd0;
    else if (io_w && ios == 3'b111) pw <= 6'd32;
    else if (ce && pw != 6'd0) pw <= pw - 1'b1;
  end
  assign      cpu_wait_n = menu ? 1'b1 : !(m1w || pw != 6'd0);

  // --- memory map ---------------------------------------------------------------
  wire       mrom_cs = menu && a[15:13] == 3'b000;
  wire       ram_cs  = menu ? a[15:14] == 2'b11 : a[15:13] == 3'b011;
  wire [12:0] ram_a  = menu ? a[12:0] : {3'b000, a[9:0]};
  wire       bios_cs = !menu && a[15:13] == 3'b000;
  wire       cart_cs = a[15] && !ram_cs;
  wire       ps_cs   = cart_cs;
  wire       rom_cs  = mrom_cs || bios_cs;
  wire [21:0] ca0 = {6'd0, a};

  // --- PSRAM requests ---------------------------------------------------------
  wire       rq   = mrd_t1 && cdiv == 1 && run;               // T1 of a memory read
  reg  [5:0] pdly;
  reg  [7:0] q_ps;
  reg        dma_wr;
  reg [21:0] dma_a;
  reg  [7:0] dma_d;
  initial begin t0 = 0; t1 = 0; we0 = 0; we1 = 0; pdly = 0; a1 = 0; d1 = 0; end
  always @(posedge clk) begin
    pdly <= {pdly[4:0], 1'b0};
    if (!reset && rq && ps_cs) begin
      pdly[0] <= 1;
      t0 <= !t0; we0 <= 0; a0 <= ca0;
    end
    if (!reset && mem_w && menu && a[15:14] == 2'b10) begin   // the menu program writes the cartridge area
      t0 <= !t0; we0 <= 1; a0 <= ca0; d0 <= dout;
    end
    if (dma_wr) begin             // the CPU waits in the menu ROM
      t0 <= !t0; we0 <= 1; a0 <= dma_a; d0 <= dma_d;
    end
    if (pdly[5]) q_ps <= a0[0] ? w0[15:8] : w0[7:0];
  end

  // --- BSRAM ------------------------------------------------------------------
  // one 16 KB array: [0000-1FFF] menu program, [2000-3FFF] BIOS
  reg [7:0] rom[0:16383], ram[0:8191];
  reg [7:0] q_rom, q_ram;
  initial $readmemh(`ROM_HEX, rom);
  always @(posedge clk) q_rom <= rom[{!menu, a[12:0]}];
  always @(posedge clk)
    if (mem_w && ram_cs) ram[ram_a] <= dout;
    else q_ram <= ram[ram_a];

  // --- loader registers ---------------------------------------------------------
  wire       creg = menu && a[7:4] == 4'h1;
  reg        cs, fast, spi_go, dma;
  reg  [7:0] spi_tx;
  reg  [9:0] dcnt;
  wire       spi_busy, spi_done;
  wire [7:0] spi_rx;
  assign sd_cs = cs;
  assign sd_active = dma;
  initial begin cs = 1; fast = 0; spi_go = 0; dma = 0; dma_wr = 0; end
  always @(posedge clk) begin
    spi_go <= 0; launch <= 0; dma_wr <= 0;
    if (dma_wr) dma_a <= dma_a + 1'b1;
    if (reset) begin
      cs <= 1; fast <= 0; dma <= 0;
    end else begin
      if (io_w && creg) case (a[3:0])
        4'h0: begin spi_tx <= dout; spi_go <= 1; end
        4'h1: {fast, cs} <= dout[1:0];
        4'h2: dma_a[7:0] <= dout;
        4'h3: dma_a[15:8] <= dout;
        4'h4: dma_a[21:16] <= dout[5:0];
        4'h5: begin dma <= 1; dcnt <= 0; spi_tx <= 8'hFF; spi_go <= 1; end
        4'h8: launch <= 1;
        default: ;
      endcase
      if (io_r && creg && a[3:0] == 7) begin spi_tx <= 8'hFF; spi_go <= 1; end
      if (dma && spi_done) begin
        dma_wr <= 1; dma_d <= spi_rx;
        dcnt <= dcnt + 1'b1;
        if (dcnt == 511) dma <= 0;
        else spi_go <= 1;
      end
    end
  end
  coleco_spi u_spi(.clk(clk), .go(spi_go), .fast(fast), .tx(spi_tx), .rx(spi_rx),
    .busy(spi_busy), .done(spi_done), .sck(sd_sck), .mosi(sd_cmd), .miso(sd_dat0));

  // --- VDP, PSG, controllers -------------------------------------------------------
  wire [7:0] vdp_q;
  wire       vdp_cs = ios == 3'b101;
  // the VDP sees the Z80 strobes as levels (it steps its own state machine on them)
  wire       vdp_rd_n = !( !rd_n && !iorq_n && m1_n && vdp_cs);
  wire       vdp_wr_n = !( !wr_n && !iorq_n && m1_n && vdp_cs);
  coleco_vdp u_vdp(.clk(clk), .reset(reset), .csr_n(vdp_rd_n), .csw_n(vdp_wr_n), .mode(a[0]),
    .din(dout), .dout(vdp_q), .int_n(vdp_int_n),
    .pix_we(pix_we), .pix_addr(pix_addr), .pix_color(pix_color), .frame_t(frame_t),
    .line_go(line_go), .frame_go(lf[1]), .run(run), .locked(locked));
  sn76489 u_psg(.clk(clk), .reset(reset), .ce(psg_ce), .wr(io_w && ios == 3'b111), .din(dout), .sample(sample));

  // controller mode: written by any write to $80-$9F (keypad) or $C0-$DF (joystick)
  reg kpmode;
  initial kpmode = 0;
  always @(posedge clk) begin
    if (reset) kpmode <= 0;
    else if (io_w && ios == 3'b100) kpmode <= 1;
    else if (io_w && ios == 3'b110) kpmode <= 0;
  end
  // bit 7 = spinner quadrature (0 when idle, like the real console: key 1 reads 7D); bits 0-3 up/right/down/left, bit 6 fire (button 1) or arm (button 2); active low
  wire [7:0] c1 = kpmode ? {1'b0, !pad1[5], 2'b11, key1} : {1'b0, !pad1[4], 2'b11, !pad1[2], !pad1[1], !pad1[3], !pad1[0]};
  wire [7:0] c2 = kpmode ? {1'b0, !pad2[5], 2'b11, key2} : {1'b0, !pad2[4], 2'b11, !pad2[2], !pad2[1], !pad2[3], !pad2[0]};

  reg [7:0] q_io;
  always @(posedge clk) if (io_r && creg)
    q_io <= a[3:0] == 1 ? {spi_busy | spi_go | dma, 7'd0} : spi_rx;
  else if (io_r) q_io <= (ios == 3'b111) ? (a[1] ? c2 : c1) : 8'hFF;
  assign din = !iorq_n ? (!m1_n ? 8'hFF : vdp_cs ? vdp_q : q_io)
             : ram_cs ? q_ram : rom_cs ? q_rom : ps_cs ? q_ps : 8'hFF;
  assign dbg_q  = vdp_q;
  assign dbg_a  = a;
  assign dbg_st = {run, menu, vdp_int_n, vdp_rd_n, vdp_wr_n, iorq_n, rd_n, wr_n};
endmodule

// SPI mode 0 byte: slow = clk/64 (337 kHz), fast = clk/4 (5.4 MHz)
module coleco_spi(
  input            clk, go, fast,
  input      [7:0] tx,
  output     [7:0] rx,
  output reg       busy, done, sck,
  output           mosi,
  input            miso
);
  reg [7:0] sr;
  reg [5:0] div;
  reg [2:0] n;
  initial begin busy = 0; done = 0; sck = 0; sr = 8'hFF; end
  assign mosi = busy ? sr[7] : 1'b1;
  assign rx = sr;
  reg bitin;
  wire tick = fast ? div[0] : (div[4:0] == 31);
  always @(posedge clk) begin
    done <= 0;
    if (!busy) begin
      sck <= 0; div <= 0; n <= 0;
      if (go) begin busy <= 1; sr <= tx; end
    end else begin
      div <= tick ? 6'd0 : div + 1'b1;
      if (tick) begin
        sck <= !sck;
        if (!sck) bitin <= miso;             // rising edge
        else begin                           // falling edge
          sr <= {sr[6:0], bitin};
          n <= n + 1'b1;
          if (n == 7) begin busy <= 0; done <= 1; end
        end
      end
    end
  end
endmodule
