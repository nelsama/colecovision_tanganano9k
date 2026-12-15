-- tb_vdp.vhd : coleco_vdp (vdp18 + VRAM + raster lock) alone, with a fake HDMI
-- raster (line ticks every 1372.8 clk, frame tick every 262) and a fake CPU that
-- programs Graphics I with text, tiles and sprites. Writes every pixel of the
-- last frame to frame.txt ("row x colour").
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity tb_vdp is
  generic (frames : integer := 4; mode_g : integer := 1);
end tb_vdp;

architecture sim of tb_vdp is
  signal clk, reset : std_logic := '0';
  signal csr_n, csw_n : std_logic := '1';
  signal mode : std_logic := '0';
  signal din, dout : std_logic_vector(7 downto 0) := (others => '0');
  signal int_n, pix_we, frame_t, line_go, frame_go, run, locked : std_logic;
  signal pix_addr : std_logic_vector(8 downto 0);
  signal pix_color : std_logic_vector(3 downto 0);
  signal done : boolean := false;
  signal nmi_count : integer := 0;
begin
  clk <= not clk after 23148 ps when not done;

  dut : entity work.coleco_vdp
    port map (clk => clk, reset => reset, csr_n => csr_n, csw_n => csw_n, mode => mode,
      din => din, dout => dout, int_n => int_n, pix_we => pix_we, pix_addr => pix_addr,
      pix_color => pix_color, frame_t => frame_t, line_go => line_go, frame_go => frame_go,
      run => run, locked => locked);

  -- fake HDMI raster: a tick every 1372.8 clk (1373 x 4, 1372 x 1)
  ticks : process
    variable n : integer := 0;
    variable k : integer := 0;
    variable per : integer;
  begin
    line_go <= '0'; frame_go <= '0';
    wait for 2 us;
    while not done loop
      line_go <= '1';
      if n = 0 then frame_go <= '1'; end if;
      wait until rising_edge(clk);
      line_go <= '0'; frame_go <= '0';
      n := (n + 1) mod 262;
      k := (k + 1) mod 5;
      if k = 0 then per := 1372; else per := 1373; end if;
      for i in 2 to per loop wait until rising_edge(clk); end loop;
    end loop;
    wait;
  end process;

  -- NMI counter (falling edge)
  process (int_n)
  begin
    if falling_edge(int_n) then nmi_count <= nmi_count + 1; end if;
  end process;

  -- fake CPU
  cpu : process
    -- the real CPU is clocked with the machine: it stops when run = 0
    procedure tick is
    begin
      wait until rising_edge(clk);
      while run = '0' loop wait until rising_edge(clk); end loop;
    end;
    procedure gap is begin for i in 1 to 200 loop tick; end loop; end;
    procedure ctl(b : integer) is
    begin
      mode <= '1'; din <= std_logic_vector(to_unsigned(b, 8)); tick;
      csw_n <= '0';
      for i in 1 to 14 loop tick; end loop;
      csw_n <= '1'; gap;
    end;
    procedure dat(b : integer) is
    begin
      mode <= '0'; din <= std_logic_vector(to_unsigned(b, 8)); tick;
      csw_n <= '0';
      for i in 1 to 14 loop tick; end loop;
      csw_n <= '1'; gap;
    end;
    procedure reg(r, v : integer) is begin ctl(v); ctl(128 + r); end;
    procedure setw(a : integer) is begin ctl(a mod 256); ctl(64 + a / 256); end;
    type rowt is array (0 to 7) of integer;
    constant pat : rowt := (16#3C#, 16#42#, 16#A5#, 16#81#, 16#A5#, 16#99#, 16#42#, 16#3C#);
    constant txt : string := "COLECOVISION TN9K";
  begin
    reset <= '1';
    wait for 1 us;
    reset <= '0';
    wait for 1 us;
    if mode_g = 1 then
      -- Graphics I: names 3800, colours 2000, patterns 0000, sprite attr 3B00, sprite pat 1800
      reg(0, 0); reg(1, 16#C0#); reg(2, 16#0E#); reg(3, 16#80#); reg(4, 0);
      reg(5, 16#76#); reg(6, 3); reg(7, 16#04#);
      setw(0);                                   -- patterns: char 0 empty, 1 = ball, 2 = solid
      for i in 0 to 7 loop dat(0); end loop;
      for i in 0 to 7 loop dat(pat(i)); end loop;
      for i in 0 to 7 loop dat(255); end loop;
      -- font: letters as simple solid/pattern blocks for chars 'A'..'Z' (65..90) = alternate
      setw(65 * 8);
      for c in 65 to 90 loop
        for i in 0 to 7 loop dat(pat(i)); end loop;
      end loop;
      setw(16#2000#);                            -- colour groups
      dat(16#F4#); dat(16#8F#); dat(16#2F#); dat(16#1F#);
      for i in 4 to 7 loop dat(16#B1#); end loop;
      for i in 8 to 31 loop dat(16#F4#); end loop;
      setw(16#3800# + 32 * 2 + 4);               -- row 2, column 4
      for i in 1 to txt'length loop dat(character'pos(txt(i))); end loop;
      setw(16#3800# + 32 * 6);
      for i in 0 to 31 loop dat(1 + i mod 2); end loop;
      setw(16#3800# + 32 * 8);
      for i in 0 to 31 loop dat(8 * 1 + 1 + (i / 8) * 8 mod 24 + 1); end loop;
      setw(16#1800#);                            -- sprite pattern 0: ball (3C42..), 1: solid
      for i in 0 to 7 loop dat(pat(i)); end loop;
      for i in 0 to 7 loop dat(255); end loop;
      setw(16#3B00#);                            -- sprite attributes: y, x, name, colour
      dat(40); dat(100); dat(0); dat(8);
      dat(40); dat(108); dat(8); dat(11);        -- overlaps: collision flag
      dat(100); dat(30); dat(0); dat(7);
      dat(16#D0#);
    end if;
    wait;
  end process;

  -- frame writer: rows counted by line ticks since the frame tick
  writer : process (clk)
    file f : text open write_mode is "frame.txt";
    variable l : line;
    variable row : integer := -1;
    variable fr : integer := 0;
    variable go_d : std_logic := '0';
    variable lt : integer := 0;
  begin
    if rising_edge(clk) then
      if line_go = '1' then
        if frame_go = '1' then
          fr := fr + 1; row := 0;
          if fr > frames then done <= true; end if;
          if fr = frames then
            -- keep only the last frame: restart the file
            null;
          end if;
        else
          row := row + 1;
        end if;
      end if;
      if pix_we = '1' and fr = frames then
        write(l, row); write(l, string'(" ")); write(l, to_integer(unsigned(pix_addr(7 downto 0))));
        write(l, string'(" ")); write(l, to_integer(unsigned(pix_color)));
        writeline(f, l);
      end if;
    end if;
  end process;
end sim;
