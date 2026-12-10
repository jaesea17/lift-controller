-- lift_top.vhd  -  LEVEL 3
-- Top level of the lift controller. Places every module, wires them
-- together and connects them to the Basys 3 pins.
--
-- Changes from Level 2 are marked  -- NEW (Level 3)
--   * UART receive path from the PIC: uart_rx -> packet_rx -> cmd_handler
--   * door_time, speed and floor_en now come from cmd_handler registers
--   * cabin calls, door close and floor sensors can now come from the PIC
--   * tx_scheduler now sends ACK / NACK / register replies

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity lift_top is
  port ( clk         : in  std_logic;
         btnC        : in  std_logic;                       -- reset
         btnU        : in  std_logic;                       -- door close
         sw          : in  std_logic_vector(15 downto 0);
         led         : out std_logic_vector(15 downto 0);
         seg         : out std_logic_vector(6 downto 0);
         an          : out std_logic_vector(3 downto 0);
         dp          : out std_logic;
         uart_tx_out : out std_logic;                       -- to the PIC (RC7)
         RsTx        : out std_logic;                       -- copy to the PC
         uart_rx_in  : in  std_logic;                       -- NEW (Level 3): from the PIC (RC6)
         RsRx        : in  std_logic );                     -- NEW (Level 3): from the PC, for testing
end entity;

architecture rtl of lift_top is
  signal rst_sync   : std_logic_vector(1 downto 0) := "11";
  signal rst        : std_logic;
  signal tick_1ms, tick_100ms, tick_200ms : std_logic;
  signal sw_db      : std_logic_vector(15 downto 0);
  signal btnU_db    : std_logic;
  -- Settings: now driven by the cmd_handler registers
  signal door_time  : unsigned(7 downto 0);
  signal speed      : unsigned(6 downto 0);
  signal floor_en   : std_logic_vector(3 downto 0);
  -- Lift wires
  signal hall_calls : std_logic_vector(5 downto 0);
  signal floor_req  : std_logic_vector(3 downto 0);
  signal current_floor, target_floor : unsigned(1 downto 0);
  signal at_floor, pos_fault, door_done : std_logic;
  signal motor_en, dir_up, door_open, clear_req, fault : std_logic;
  signal direction  : std_logic_vector(1 downto 0);
  signal pwm_out    : std_logic;
  signal d3, d2, d1, d0 : unsigned(3 downto 0);
  -- Status packet (Level 2)
  signal fault_code : std_logic_vector(2 downto 0);
  signal status_a, status_b : std_logic_vector(7 downto 0);
  signal tx_line    : std_logic;
  -- NEW (Level 3): receive path
  signal rx_line    : std_logic;
  signal rx_byte    : std_logic_vector(7 downto 0);
  signal rx_valid   : std_logic;
  signal pkt_type, pkt_a, pkt_b : std_logic_vector(7 downto 0);
  signal pkt_valid  : std_logic;
  -- NEW (Level 3): command outputs
  signal cabin_pulse : std_logic_vector(3 downto 0);
  signal close_pulse : std_logic;
  signal pic_sensors : std_logic_vector(3 downto 0);
  signal reply_req   : std_logic;
  signal reply_type, reply_a, reply_b : std_logic_vector(7 downto 0);
  -- NEW (Level 3): combined inputs (VHDL-93 can't put "a or b" inside a port map)
  signal cabin_all   : std_logic_vector(3 downto 0);
  signal close_all   : std_logic;
  signal sensors_all : std_logic_vector(3 downto 0);
begin
  ---------------------------------------------------------------------
  -- Reset synchroniser and timing ticks
  ---------------------------------------------------------------------
  process(clk)
  begin
    if rising_edge(clk) then rst_sync <= rst_sync(0) & btnC; end if;
  end process;
  rst <= rst_sync(1);

  t1: entity work.tick_gentn generic map ( MAX_COUNT => 99_999)        -- 1 ms
      port map (clk => clk, rst => rst, tick => tick_1ms);
  t2: entity work.tick_gentn generic map (MAX_COUNT => 9_999_999)     -- 100 ms
      port map (clk => clk, rst => rst, tick => tick_100ms);
  t3: entity work.tick_gentn generic map (MAX_COUNT => 19_999_999)    -- 200 ms
      port map (clk => clk, rst => rst, tick => tick_200ms);

  ---------------------------------------------------------------------
  -- Debouncers
  ---------------------------------------------------------------------
  gen_db: for i in 0 to 15 generate
    db: entity work.debounce
        port map (clk => clk, tick_1ms => tick_1ms, data_in => sw(i), data_out => sw_db(i));
  end generate;
  db_u: entity work.debounce
        port map (clk => clk, tick_1ms => tick_1ms, data_in => btnU, data_out => btnU_db);

  ---------------------------------------------------------------------
  -- NEW (Level 3): receive path from the PIC
  ---------------------------------------------------------------------
  -- Both UART lines idle high, so AND-ing them lets either the PIC or the
  -- PC send commands without changing the XDC. Don't send from both at once.
  rx_line <= uart_rx_in and RsRx;

  urx: entity work.uart_rx
    port map (clk => clk, rst => rst, rx => rx_line, data => rx_byte, valid => rx_valid);

  prx: entity work.packet_rx
    port map (clk => clk, rst => rst, tick_1ms => tick_1ms,
              byte_in => rx_byte, byte_valid => rx_valid,
              ptype => pkt_type, pa => pkt_a, pb => pkt_b, pkt_valid => pkt_valid);

  cmd: entity work.cmd_handler
    port map (clk => clk, rst => rst, pkt_valid => pkt_valid,
              ptype => pkt_type, pa => pkt_a, pb => pkt_b,
              cabin_pulse => cabin_pulse, close_pulse => close_pulse,
              sensors => pic_sensors,
              door_time => door_time, speed => speed, floor_en => floor_en,
              reply_req => reply_req, reply_type => reply_type,
              reply_a => reply_a, reply_b => reply_b);

  -- Board switches still work alongside the PIC (keep them OFF when using the PIC)
  cabin_all   <= sw_db(15 downto 12) or cabin_pulse;   -- cabin buttons
  close_all   <= btnU_db or close_pulse;              -- door close
  sensors_all <= sw_db(11 downto 8) or pic_sensors;   -- floor sensors

  ---------------------------------------------------------------------
  -- Lift modules
  ---------------------------------------------------------------------
  req: entity work.requests
    port map ( clk => clk, reset => rst, hall_input => sw_db(5 downto 0),
               cabin_input => cabin_all, floor_enable => floor_en,               -- NEW (Level 3)
               clear_request => clear_req, clear_floor => current_floor,
               hall_calls => hall_calls, floor_request => floor_req );

  pos: entity work.position
    port map ( clk => clk, reset => rst, sensors => sensors_all,             -- NEW (Level 3)
               current_floor => current_floor, at_floor => at_floor,
               pos_fault => pos_fault );

  dt: entity work.door_timing
    port map ( clk => clk, reset => rst, run => door_open, tick_100ms => tick_100ms,
               door_timer => door_time, done => door_done );

  fsm: entity work.lift_FSM
    port map ( clk => clk, reset => rst, current_floor => current_floor,
               at_floor => at_floor, floor_request => floor_req,
               pos_fault => pos_fault, top_limit => sw_db(7),
               bottom_limit => sw_db(6), door_done => door_done,
               close_btn => close_all,                                     -- NEW (Level 3)
               motor_enable => motor_en, dir_up => dir_up,
               door_open => door_open, clear_request => clear_req, fault => fault,
               direction => direction, target_floor => target_floor );

  mot: entity work.pwm
    port map ( clk => clk, reset => rst, enable => motor_en, duty => speed,
               pwm_out => pwm_out );

  ---------------------------------------------------------------------
  -- 7-segment display: current floor, direction, blank, target floor
  ---------------------------------------------------------------------
  d3 <= resize(current_floor, 4) + 1;
  d2 <= "1101" when fault = '1' else
        "1010" when direction = "01" else
        "1011" when direction = "10" else "1100";
  d1 <= "1111";
  d0 <= resize(target_floor, 4) + 1;

  disp: entity work.seg7_mux
    port map ( clk => clk, tick_1ms => tick_1ms, d3 => d3, d2 => d2,
               d1 => d1, d0 => d0, seg => seg, an => an );
  dp <= '1';

  ---------------------------------------------------------------------
  -- LEDs
  ---------------------------------------------------------------------
  led(5 downto 0) <= hall_calls;
  led(9 downto 6) <= floor_req;
  led(10) <= fault;
  led(11) <= not door_open;
  led(12) <= door_open;
  led(13) <= '1' when direction = "10" else '0';
  led(14) <= '1' when direction = "01" else '0';
  led(15) <= pwm_out;

  ---------------------------------------------------------------------
  -- Status packets and replies to the PIC
  ---------------------------------------------------------------------
  fault_code <= "001" when pos_fault = '1' else
                "010" when sw_db(6) = '1' or sw_db(7) = '1' else
                "000";
  status_a <= fault & door_open & direction &
              std_logic_vector(target_floor) & std_logic_vector(current_floor);
  status_b <= '0' & fault_code & floor_req;

  txs: entity work.tx_scheduler
    port map ( clk => clk, rst => rst, tick_200ms => tick_200ms,
               status_a => status_a, status_b => status_b,
               reply_req => reply_req,                                     -- NEW (Level 3)
               reply_type => reply_type, reply_a => reply_a, reply_b => reply_b,
               tx => tx_line );

  uart_tx_out <= tx_line;
  RsTx        <= tx_line;
end architecture;