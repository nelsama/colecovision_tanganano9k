-- coleco_vdp.vhd : TMS9918A (vdp18 by Arnim Laeuger) + 16 KB VRAM + raster lock.
--
-- The machine stops (run = 0) at the end of every line until line_go, and at
-- the end of line -25 until line_go together with frame_go: the HDMI raster is
-- the master. All enables (VDP and, through run, the CPU) stop together.
-- clk = 4 clk per dot (clk_en_10m7 every 2 clk); 342 dots x 262 lines.
-- The VDP line counter runs -40..221 and increments when the dot counter is
-- -32; "line L" is the dots from -31 to -32 of the next one. The picture is
-- lines 0..191, dots 0..255 (text mode: 8..247). The HDMI window is lines
-- -24..215 (24 border lines above and below), written to the pixel buffer.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity coleco_vdp is
  port (
    clk       : in  std_logic;
    reset     : in  std_logic;
    -- CPU side: levels, active low, held while the Z80 strobe lasts
    csr_n     : in  std_logic;
    csw_n     : in  std_logic;
    mode      : in  std_logic;                      -- A0: 1 = control / status
    din       : in  std_logic_vector(7 downto 0);
    dout      : out std_logic_vector(7 downto 0);
    int_n     : out std_logic;
    -- video
    pix_we    : out std_logic;
    pix_addr  : out std_logic_vector(8 downto 0);   -- {line[0], x}
    pix_color : out std_logic_vector(3 downto 0);   -- TMS9918 colour number
    frame_t   : out std_logic;                      -- toggles at the first output line
    line_go   : in  std_logic;
    frame_go  : in  std_logic;
    run       : out std_logic;
    locked    : out std_logic                       -- was waiting at the frame tick
  );
end coleco_vdp;

architecture rtl of coleco_vdp is
  signal tog, started, run_s, ce10    : std_logic;
  signal ce5, text_s                  : std_logic;
  signal pix_s, line_s                : std_logic_vector(8 downto 0);
  signal vram_we                      : std_logic;
  signal vram_a                       : std_logic_vector(0 to 13);
  signal vram_do, vram_di             : std_logic_vector(0 to 7);
  signal col_s                        : std_logic_vector(0 to 3);
  signal cd_o                         : std_logic_vector(0 to 7);
  signal reset_n                      : std_logic;

  type vram_t is array (0 to 16383) of std_logic_vector(7 downto 0);
  signal vram : vram_t := (others => (others => '0'));

  signal hold, fresh   : std_logic;
  signal pixn, linen   : integer range -256 to 255;
  signal x_i           : integer range -256 to 255;
  signal in_win        : boolean;
begin
  reset_n <= not reset;
  pixn  <= to_integer(signed(pix_s));
  linen <= to_integer(signed(line_s));

  -- stall: right after the dot -32 is reached (before the next enable)
  hold  <= '1' when pixn = -32 and tog = '0' and fresh = '1' else '0';
  run_s <= '1' when hold = '0' or started = '1' else '0';
  run   <= run_s;
  ce10  <= tog and run_s;

  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' or hold = '0' then
        started <= '0';
      elsif started = '0' and line_go = '1' and (linen /= -25 or frame_go = '1') then
        started <= '1';
      end if;
      if reset = '1' then
        fresh <= '0';
      elsif ce10 = '1' then
        fresh <= ce5;                   -- hold once per dot, right after its enable
      end if;
      if reset = '1' then
        locked <= '0';
        tog <= '0';
        frame_t <= '0';
      else
        if run_s = '1' then tog <= not tog; end if;
        if line_go = '1' and frame_go = '1' then
          if hold = '1' and linen = -25 then locked <= '1'; else locked <= '0'; end if;
        end if;
        if hold = '1' and started = '0' and line_go = '1' and linen = -25 and frame_go = '1' then
          frame_t <= not frame_t;
        end if;
      end if;
    end if;
  end process;

  u_vdp : entity work.vdp18_core
    generic map (is_pal_g => 0, compat_rgb_g => 0)
    port map (
      clk_i         => clk,
      clk_en_10m7_i => ce10,
      reset_n_i     => reset_n,
      csr_n_i       => csr_n,
      csw_n_i       => csw_n,
      mode_i        => mode,
      int_n_o       => int_n,
      cd_i          => din,
      cd_o          => cd_o,
      vram_we_o     => vram_we,
      vram_a_o      => vram_a,
      vram_d_o      => vram_do,
      vram_d_i      => vram_di,
      border_i      => '0',
      col_o         => col_s,
      rgb_r_o       => open,
      rgb_g_o       => open,
      rgb_b_o       => open,
      hsync_n_o     => open,
      vsync_n_o     => open,
      blank_n_o     => open,
      hblank_o      => open,
      vblank_o      => open,
      comp_sync_n_o => open,
      ss_d_o        => open,
      dbg_ce5_o     => ce5,
      dbg_pix_o     => pix_s,
      dbg_line_o    => line_s,
      dbg_text_o    => text_s
    );
  dout <= cd_o;

  -- 16 KB VRAM, one port, 1 clk read latency
  process (clk)
  begin
    if rising_edge(clk) then
      vram_di <= vram(to_integer(unsigned(vram_a)));
      if vram_we = '1' then
        vram(to_integer(unsigned(vram_a))) <= vram_do;
      end if;
    end if;
  end process;

  -- picture: at every dot enable, col_s is the dot num_pix of the line num_line
  x_i    <= pixn + 8 when text_s = '1' else pixn;
  in_win <= linen >= -24 and linen <= 215 and x_i >= 0 and x_i <= 255;
  process (clk)
  begin
    if rising_edge(clk) then
      pix_we <= '0';
      if ce5 = '1' and run_s = '1' and in_win and reset = '0' then
        pix_we    <= '1';
        pix_addr  <= line_s(0) & std_logic_vector(to_unsigned(x_i, 8));
        pix_color <= col_s;
      end if;
    end if;
  end process;
end rtl;
