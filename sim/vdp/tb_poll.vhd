-- tb_poll.vhd : the CPU polls the VDP status for the frame flag (as menu.c vblank() does)
-- and counts frames; reports when the flag is seen.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_poll is
  generic (frames : integer := 40);
end tb_poll;

architecture sim of tb_poll is
  signal clk, reset : std_logic := '0';
  signal csr_n, csw_n : std_logic := '1';
  signal mode : std_logic := '0';
  signal din, dout : std_logic_vector(7 downto 0) := (others => '0');
  signal int_n, pix_we, frame_t, line_go, frame_go, run, locked : std_logic;
  signal pix_addr : std_logic_vector(8 downto 0);
  signal pix_color : std_logic_vector(3 downto 0);
  signal done : boolean := false;
  signal seen : integer := 0;
  signal tf : integer := 0;
begin
  clk <= not clk after 23148 ps when not done;
  dut : entity work.coleco_vdp
    port map (clk => clk, reset => reset, csr_n => csr_n, csw_n => csw_n, mode => mode,
      din => din, dout => dout, int_n => int_n, pix_we => pix_we, pix_addr => pix_addr,
      pix_color => pix_color, frame_t => frame_t, line_go => line_go, frame_go => frame_go,
      run => run, locked => locked);

  ticks : process
    variable n, k, per : integer := 0;
  begin
    line_go <= '0'; frame_go <= '0';
    wait for 2 us;
    while not done loop
      line_go <= '1';
      if n = 0 then frame_go <= '1'; tf <= tf + 1; if tf >= frames then done <= true; end if; end if;
      wait until rising_edge(clk);
      line_go <= '0'; frame_go <= '0';
      n := (n + 1) mod 262;
      k := (k + 1) mod 5;
      if k = 0 then per := 1372; else per := 1373; end if;
      for i in 2 to per loop wait until rising_edge(clk); end loop;
    end loop;
    wait;
  end process;

  cpu : process
    procedure tick is
    begin
      wait until rising_edge(clk);
      while run = '0' loop wait until rising_edge(clk); end loop;
    end;
    procedure ctl(b : integer) is
    begin
      mode <= '1'; din <= std_logic_vector(to_unsigned(b, 8)); tick;
      csw_n <= '0';
      for i in 1 to 14 loop tick; end loop;
      csw_n <= '1';
      for i in 1 to 200 loop tick; end loop;
    end;
    variable v : std_logic_vector(7 downto 0);
    variable cnt : integer := 0;
  begin
    reset <= '1'; wait for 1 us; reset <= '0'; wait for 1 us;
    ctl(16#00#); ctl(128); ctl(16#C0#); ctl(129);       -- R0 = 0, R1 = $C0 (display on)
    while not done loop
      mode <= '1';
      tick;
      csr_n <= '0';
      for i in 1 to 12 loop tick; end loop;
      v := dout;                                         -- the Z80 samples near the end
      tick;
      csr_n <= '1';
      if v(7) = '1' then
        cnt := cnt + 1;
        report "F seen " & integer'image(cnt) & " at " & time'image(now) & " frame tick " & integer'image(tf);
      end if;
      for i in 1 to 30 loop tick; end loop;              -- loop overhead of the C code
    end loop;
    wait;
  end process;
end sim;
