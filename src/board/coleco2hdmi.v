// coleco2hdmi.v : TMS9918 pixels (4-bit colour numbers + palette) -> 720x480p raster (858 x 525 at 27 MHz, 59.94 Hz).
// One VDP line = 2 HDMI lines; the picture is 256 x 2.5 = 640 pixels wide
// (centre pixel of every pair blended), 240 x 2 lines high. The raster is the
// master: line_t toggles at the start of every even line (262 per frame) and
// the machine starts a scanline; line_f = 1 marks line 522, where output line 0
// (VDP line 238, top border) starts. VDP line n is written during HDMI lines 2n-2 .. 2n-1 and shown in
// 2n .. 2n+1 (2-line buffer).
// r, g, b, hs, vs, de come 2 clk after h_tx, v_tx (as hdmi_tx needs).
module coleco2hdmi(
  input             clk,        // machine side
  input             we,
  input      [8:0]  waddr,
  input      [3:0]  wdata,
  input             clk_pix,
  output reg        line_t, line_f,
  output reg [9:0]  h_tx, v_tx,
  output reg [7:0]  r, g, b,
  output reg        hs, vs, de
);
  localparam H_TOT = 858, V_TOT = 525, X0 = 40;

  reg [3:0] lb[0:511];
  always @(posedge clk) if (we) lb[waddr] <= wdata;

  reg [9:0] h, v, h_d, v_d;
  reg [2:0] ph;       // phase of the 2.5x scaler, 0..4
  reg [7:0] px;
  initial begin h = 0; v = 0; ph = 0; px = 0; line_t = 0; line_f = 0; end

  always @(posedge clk_pix) begin
    if (h == H_TOT - 1) begin
      h <= 0;
      v <= (v == V_TOT - 1) ? 10'd0 : v + 1'b1;
    end else h <= h + 1'b1;

    if (h < X0) begin ph <= 0; px <= 0; end
    else begin                              // pixel sequence a a b b b
      ph <= (ph == 4) ? 3'd0 : ph + 1'b1;
      if (ph == 1 || ph == 4) px <= px + 1'b1;
    end

    if (h == 0 && !v[0] && v != 524) begin
      line_t <= !line_t;
      line_f <= (v == 522);
    end
    // the picture pipeline is 4 stages long
    h_d <= h;  h_tx <= h_d;
    v_d <= v;  v_tx <= v_d;
  end

  // stage 1: address (px valid for pixel h-1)   stage 2: colour number
  // stage 3: rgb   stage 4: output
  reg [3:0]  c2;
  reg        vis1, vis2, vis3, bl1, bl2, bl3, de1, de2, de3, hs1, hs2, hs3, vs1, vs2, vs3;
  reg [8:0]  ra;
  // TMS9918A palette (colour 0 = transparent: shown black here, the VDP
  // already replaces it by the backdrop colour)
  reg [23:0] pal;
  always @* case (c2)
    4'd0:  pal = 24'h000000;  4'd1:  pal = 24'h000000;
    4'd2:  pal = 24'h21C842;  4'd3:  pal = 24'h5EDC78;
    4'd4:  pal = 24'h5455ED;  4'd5:  pal = 24'h7D76FC;
    4'd6:  pal = 24'hD4524D;  4'd7:  pal = 24'h42EBF5;
    4'd8:  pal = 24'hFC5554;  4'd9:  pal = 24'hFF7978;
    4'd10: pal = 24'hD4C154;  4'd11: pal = 24'hE6CE80;
    4'd12: pal = 24'h21B03B;  4'd13: pal = 24'hC95BBA;
    4'd14: pal = 24'hCCCCCC;  default: pal = 24'hFFFFFF;
  endcase
  reg [23:0] rgb3, prev;
  // centre pixel of every pair = average of its neighbours
  wire [8:0] ar = rgb3[23:16] + prev[23:16];
  wire [8:0] ag = rgb3[15:8]  + prev[15:8];
  wire [8:0] ab = rgb3[7:0]   + prev[7:0];
  wire [7:0] sr = bl3 ? ar[8:1] : rgb3[23:16];
  wire [7:0] sg = bl3 ? ag[8:1] : rgb3[15:8];
  wire [7:0] sb = bl3 ? ab[8:1] : rgb3[7:0];

  always @(posedge clk_pix) begin
    ra   <= {v[1], px};
    vis1 <= h >= X0 && h < X0 + 640 && v < 480;
    bl1  <= ph == 2;
    de1  <= h < 720 && v < 480;
    hs1  <= !(h >= 736 && h < 798);
    vs1  <= !((v > 489 || (v == 489 && h >= 736)) && (v < 495 || (v == 495 && h < 736)));
    c2   <= lb[ra];
    {vis2, bl2, de2, hs2, vs2} <= {vis1, bl1, de1, hs1, vs1};
    rgb3 <= pal;  prev <= rgb3;
    {vis3, bl3, de3, hs3, vs3} <= {vis2, bl2, de2, hs2, vs2};
    {de, hs, vs} <= {de3, hs3, vs3};
    r <= vis3 ? sr : 8'd0;
    g <= vis3 ? sg : 8'd0;
    b <= vis3 ? sb : 8'd0;
  end
endmodule
