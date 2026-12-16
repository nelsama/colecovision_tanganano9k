// coleco_uart.v : terminal keyboard for the controllers (115200 8N1 on the board's USB UART).
//
// Each character holds its key HOLD_MS (the terminal's key repeat keeps it held); a different
// keypad key that arrives meanwhile waits its turn, so "1" followed by Enter, as a line-mode
// terminal sends it, still gives the game a full "1".
//   0-9 * #            keypad
//   w a s d, arrows    up, left, down, right (arrows are ESC [ A/D/B/C)
//   space, z, Enter    button 1 (the left side button; Enter opens in the menu)
//   x, Backspace, Del  button 2 (the right side button; back in the menu)
//   c                  which controller gets the keys: 1, 2, both (the menu always starts at 1)
//   m                  back to the menu
//   ?                  help
// The keypad value is what the console port reads (F = none): 0=A 1=D 2=7 3=C 4=2 5=3 6=E 7=5
// 8=1 9=B *=6 #=9. Opposite directions cancel.
module coleco_uart #(
  parameter CLK_HZ  = 21600000,
  parameter BAUD    = 115200,
  parameter HOLD_MS = 100,      // directions and buttons (more would make the menu repeat)
  parameter HOLD_K_MS = 300     // keypad: a finger holds it longer than a game polls
) (
  input            clk,
  input            uart_rx,
  output           uart_tx,
  input            menu,           // the machine is in the menu: controller 1 only
  output     [5:0] pad1, pad2,     // active high: 0 U, 1 D, 2 L, 3 R, 4 button 1, 5 button 2
  output     [3:0] key1, key2,     // keypad code, F = none
  output reg       menu_req        // one clk: go to the menu
);
  localparam DIV  = (CLK_HZ + BAUD / 2) / BAUD;
  localparam HOLD   = CLK_HZ / 1000 * HOLD_MS;
  localparam HOLD_K = CLK_HZ / 1000 * HOLD_K_MS;

  // --- receiver ---------------------------------------------------------------
  reg [2:0]  rx_s = 3'b111;
  reg        rx_busy = 0, rx_valid = 0;
  reg [15:0] rx_cnt = 0;
  reg [3:0]  rx_bit = 0;
  reg [7:0]  rx_sh = 0, rx_data = 0;
  always @(posedge clk) begin
    rx_s <= {rx_s[1:0], uart_rx};
    rx_valid <= 0;
    if (!rx_busy) begin
      if (!rx_s[2]) begin rx_busy <= 1; rx_cnt <= DIV / 2; rx_bit <= 0; end
    end else if (rx_cnt != 0) rx_cnt <= rx_cnt - 1'b1;
    else begin
      rx_cnt <= DIV - 1;
      rx_bit <= rx_bit + 1'b1;
      if (rx_bit == 0) begin
        if (rx_s[2]) rx_busy <= 0;                    // a glitch, not a start bit
      end else if (rx_bit <= 8) rx_sh <= {rx_s[2], rx_sh[7:1]};
      else begin
        rx_busy <= 0;
        if (rx_s[2]) begin rx_valid <= 1; rx_data <= rx_sh; end
      end
    end
  end

  // --- keys -------------------------------------------------------------------
  function [3:0] kcode(input [7:0] c);
    case (c)
      "0": kcode = 4'hA;  "1": kcode = 4'hD;  "2": kcode = 4'h7;  "3": kcode = 4'hC;
      "4": kcode = 4'h2;  "5": kcode = 4'h3;  "6": kcode = 4'hE;  "7": kcode = 4'h5;
      "8": kcode = 4'h1;  "9": kcode = 4'hB;  "*": kcode = 4'h6;  "#": kcode = 4'h9;
      default: kcode = 4'hF;
    endcase
  endfunction
  function [3:0] dcode(input [7:0] c);                // U D L R
    case (c)
      "w", "W": dcode = 4'b1000;  "s", "S": dcode = 4'b0100;
      "a", "A": dcode = 4'b0010;  "d", "D": dcode = 4'b0001;
      default:  dcode = 4'b0000;
    endcase
  endfunction
  function [1:0] bcode(input [7:0] c);                // button 2, button 1
    case (c)
      " ", "z", "Z", 8'h0D, 8'h0A: bcode = 2'b01;
      "x", "X", 8'h08, 8'h7F:      bcode = 2'b10;
      default: bcode = 2'b00;
    endcase
  endfunction

  reg [1:0]  esc = 0;
  reg [3:0]  t_key = 4'hF, q_key = 4'hF, t_dir = 0;
  reg [1:0]  t_btn = 0;
  reg [22:0] k_tm = 0, d_tm = 0, b_tm = 0;
  reg        q_have = 0;
  reg [1:0]  tgt = 0;                                 // 0 controller 1, 1 controller 2, 2 both
  reg        help_ev = 0, tgt_ev = 0;        // one clk, from the receiver
  reg        req_help = 0, req_tgt = 0;      // waiting for the transmitter
  initial menu_req = 0;
  always @(posedge clk) begin
    menu_req <= 0;
    help_ev <= 0;
    tgt_ev <= 0;
    if (k_tm != 0) k_tm <= k_tm - 1'b1;
    else if (q_have) begin t_key <= q_key; k_tm <= HOLD_K; q_have <= 0; end
    else t_key <= 4'hF;
    if (d_tm != 0) d_tm <= d_tm - 1'b1; else t_dir <= 0;
    if (b_tm != 0) b_tm <= b_tm - 1'b1; else t_btn <= 0;
    if (menu) tgt <= 0;
    if (rx_valid) begin
      if (esc == 2) begin                             // ESC [ x: cursor keys
        esc <= 0;
        case (rx_data)
          "A": begin t_dir <= 4'b1000; d_tm <= HOLD; end
          "B": begin t_dir <= 4'b0100; d_tm <= HOLD; end
          "D": begin t_dir <= 4'b0010; d_tm <= HOLD; end
          "C": begin t_dir <= 4'b0001; d_tm <= HOLD; end
          default: ;
        endcase
      end else if (esc == 1 && rx_data == "[") esc <= 2;
      else if (rx_data == 8'h1B) esc <= 1;
      else begin
        esc <= 0;
        if (kcode(rx_data) != 4'hF) begin
          if (k_tm != 0 && t_key != kcode(rx_data)) begin q_key <= kcode(rx_data); q_have <= 1; end
          else begin t_key <= kcode(rx_data); k_tm <= HOLD_K; q_have <= 0; end
        end
        if (dcode(rx_data) != 0) begin t_dir <= dcode(rx_data); d_tm <= HOLD; end
        if (bcode(rx_data) != 0) begin t_btn <= bcode(rx_data); b_tm <= HOLD; end
        if (rx_data == "m" || rx_data == "M") menu_req <= 1;
        if (rx_data == "c" || rx_data == "C") begin tgt <= (tgt == 2) ? 2'd0 : tgt + 1'b1; tgt_ev <= 1; end
        if (rx_data == "?") help_ev <= 1;
      end
    end
  end

  wire [3:0] d = {t_dir[3] & !t_dir[2], t_dir[2] & !t_dir[3], t_dir[1] & !t_dir[0], t_dir[0] & !t_dir[1]};
  // pad bits: 0 U, 1 D, 2 L, 3 R, 4 button 1, 5 button 2 (d = U D L R)
  wire [5:0] tpad = {t_btn[1], t_btn[0], d[0], d[1], d[2], d[3]};
  assign pad1 = (tgt != 1) ? tpad : 6'd0;
  assign pad2 = (tgt != 0) ? tpad : 6'd0;
  assign key1 = (tgt != 1) ? t_key : 4'hF;
  assign key2 = (tgt != 0) ? t_key : 4'hF;

  // --- transmitter: help text and the controller choice -----------------------------
  function integer slen(input [8*256-1:0] t);         // text length (the text is right aligned)
    integer i;
    begin slen = 0; for (i = 0; i < 256; i = i + 1) if (t[8*i +: 8] != 0) slen = i + 1; end
  endfunction
  localparam [8*256-1:0] HELP =
    "COLECOVISION TN9K - terminal keys\015\n0-9 * #   keypad\015\nw a s d or arrows   move\015\nspace z Enter   button 1\015\nx Backspace   button 2\015\nc   controller 1 / 2 / both\015\nm   menu     ?   this help\015\n";
  localparam [8*256-1:0] T0 = "CONTROLLER 1\015\n";
  localparam [8*256-1:0] T1 = "CONTROLLER 2\015\n";
  localparam [8*256-1:0] T2 = "BOTH CONTROLLERS\015\n";
  localparam HN = slen(HELP), N0 = slen(T0), N1 = slen(T1), N2 = slen(T2);

  reg [9:0]  tx_sh = 10'h3FF;                         // {stop, data, start}, sent from bit 0
  reg [3:0]  tx_n = 0;
  reg [15:0] tx_cnt = 0;
  reg        tx_busy = 0;
  reg [1:0]  msg = 0;                                 // 0 idle, 1 help, 2 controller message
  reg [1:0]  mtgt = 0;
  reg [7:0]  idx = 0;
  reg [24:0] boot = 0;                                // the help goes out once, ~0.8 s after power-up
  reg        sent = 0;
  assign uart_tx = tx_busy ? tx_sh[0] : 1'b1;
  wire [7:0] hch = HELP[8*(HN - 1 - idx) +: 8];
  wire [7:0] c0  = T0[8*(N0 - 1 - idx) +: 8];
  wire [7:0] c1  = T1[8*(N1 - 1 - idx) +: 8];
  wire [7:0] c2  = T2[8*(N2 - 1 - idx) +: 8];
  wire [7:0] tch = mtgt == 0 ? c0 : mtgt == 1 ? c1 : c2;
  wire [7:0] tlen = mtgt == 0 ? N0 : mtgt == 1 ? N1 : N2;
  always @(posedge clk) begin
    if (help_ev) req_help <= 1;
    if (tgt_ev) req_tgt <= 1;
    if (!sent) begin
      boot <= boot + 1'b1;
      if (boot[24]) begin sent <= 1; req_help <= 1; end
    end
    if (tx_busy) begin
      if (tx_cnt != 0) tx_cnt <= tx_cnt - 1'b1;
      else begin
        tx_cnt <= DIV - 1;
        tx_sh <= {1'b1, tx_sh[9:1]};
        tx_n <= tx_n + 1'b1;
        if (tx_n == 9) tx_busy <= 0;
      end
    end else if (msg == 0) begin
      if (req_help) begin req_help <= 0; msg <= 1; idx <= 0; end
      else if (req_tgt) begin req_tgt <= 0; msg <= 2; idx <= 0; mtgt <= tgt; end
    end else if ((msg == 1 && idx == HN) || (msg == 2 && idx == tlen)) msg <= 0;
    else begin
      tx_sh <= {1'b1, (msg == 1) ? hch : tch, 1'b0};
      tx_busy <= 1; tx_cnt <= DIV - 1; tx_n <= 0;
      idx <= idx + 1'b1;
    end
  end
endmodule
