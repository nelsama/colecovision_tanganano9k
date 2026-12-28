// coleco_pad.v : the ColecoVision controller from a Sega Genesis pad
// (genesis_pad.v) or an Atari stick. All active high.
//   B fire 1, C fire 2, Start keypad 1
//   A opens the on-screen keypad: d-pad chooses, B presses (release closes),
//   A or C close it without pressing
//   X held 0.4 s: menu;  Y + Z or S2 held 2 s: leave the core
// In the menu Start is fire 1 and there is no keypad. tick: one clk every 12.1 ms.
module coleco_pad(
  input            clk, tick, menu,
  input            up, down, left, right, b, c, a, start, x, y, z,
  input            board_key1, s2,
  output     [5:0] pad,                // 0 U 1 D 2 L 3 R 4 fire 1 5 fire 2
  output     [3:0] key,                // keypad code the console reads, F = none
  output reg       kp_open = 0,
  output     [3:0] kp_sel,             // {row, column}: 1 2 3 / 4 5 6 / 7 8 9 / * 0 #
  output           to_menu,
  output reg       leave = 0
);
  localparam MENU_T = 6'd33, EXIT_T = 8'd165;
  reg [1:0] row = 0, col = 0;
  reg [3:0] dd = 0;                    // d-pad, one clk ago
  reg       ad = 0, bd = 0, cd = 0, pressed = 0, hold = 0, sm = 0;
  assign kp_sel = {row, col};

  reg [3:0] code;                      // as coleco_sys expects it
  always @* case (kp_sel)
    4'b00_00: code = 4'hD;
    4'b00_01: code = 4'h7;
    4'b00_10: code = 4'hC;
    4'b01_00: code = 4'h2;
    4'b01_01: code = 4'h3;
    4'b01_10: code = 4'hE;
    4'b10_00: code = 4'h5;
    4'b10_01: code = 4'h1;
    4'b10_10: code = 4'hB;
    4'b11_00: code = 4'h6;
    4'b11_01: code = 4'hA;
    4'b11_10: code = 4'h9;
    default: code = 4'hF;
  endcase

  // opposite directions together are ignored
  wire [3:0] dir = {right & !left, left & !right, down & !up, up & !down};
  // hold: the buttons used in the keypad do not reach the game until released
  wire [1:0] fire = (hold || kp_open) ? 2'b00 : {c, b | (start & menu)};
  assign pad = {fire, kp_open ? 4'd0 : dir};
  assign key = kp_open ? (b && pressed ? code : 4'hF)
             : ((start && !menu && !sm) || board_key1) ? 4'hD : 4'hF;

  reg [5:0] mc = 0;
  reg [7:0] ec = 0;
  assign to_menu = mc == MENU_T;
  wire ex = (y && z) || s2;

  always @(posedge clk) begin
    dd <= dir; ad <= a; bd <= b; cd <= c;
    if (!start) sm <= 0; else if (menu) sm <= 1;   // the Start that opened a game is not a key
    if (!b && !c) hold <= 0;
    if (menu) begin
      kp_open <= 0; row <= 0; col <= 0;
    end else if (!kp_open) begin
      pressed <= 0;
      if (a && !ad) kp_open <= 1;
    end else begin
      if (dir[0] && !dd[0]) row <= row - 1'b1;             // 4 rows wrap by themselves
      if (dir[1] && !dd[1]) row <= row + 1'b1;
      if (dir[2] && !dd[2]) col <= col == 0 ? 2'd2 : col - 1'b1;
      if (dir[3] && !dd[3]) col <= col == 2 ? 2'd0 : col + 1'b1;
      if (b && !bd) pressed <= 1;          // a fire already held does not press
      if ((pressed && !b) || (a && !ad) || (c && !cd)) begin
        kp_open <= 0; hold <= b || c;
      end
    end

    if (!x || menu) mc <= 0; else if (tick && mc != MENU_T) mc <= mc + 1'b1;
    if (!ex) ec <= 0; else if (tick && ec != EXIT_T) ec <= ec + 1'b1;
    if (ec == EXIT_T) leave <= 1;
  end
endmodule
