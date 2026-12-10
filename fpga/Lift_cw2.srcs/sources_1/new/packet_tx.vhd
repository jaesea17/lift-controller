----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/05/2026 08:26:44 PM
-- Design Name: 
-- Module Name: packet_tx - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
-- 
----------------------------------------------------------------------------------


library ieee;
use ieee.std_logic_1164.all;

entity packet_tx is
  port ( clk, rst      : in  std_logic;
         send          : in  std_logic;                 -- pulse
         ptype, pa, pb : in  std_logic_vector(7 downto 0);
         busy          : out std_logic;
         tx            : out std_logic );
end entity;

architecture rtl of packet_tx is
  type byte_array is array (0 to 4) of std_logic_vector(7 downto 0);
  type st_t is (IDLE, LOAD, WAIT_DONE);
  signal pkt     : byte_array := (others => (others => '0'));
  signal st      : st_t := IDLE;
  signal idx     : natural range 0 to 4 := 0;
  signal u_start : std_logic := '0';
  signal u_busy  : std_logic;
  signal u_data  : std_logic_vector(7 downto 0) := (others => '0');
begin
  u_tx: entity work.uart_tx
    port map (clk => clk, rst => rst, start => u_start, data => u_data,
              tx => tx, busy => u_busy);

  process(clk)
  begin
    if rising_edge(clk) then
      u_start <= '0';
      if rst = '1' then
        st <= IDLE;
      else
        case st is
          when IDLE =>
            if send = '1' then
              pkt(0) <= x"AA";
              pkt(1) <= ptype;
              pkt(2) <= pa;
              pkt(3) <= pb;
              pkt(4) <= ptype xor pa xor pb;            -- checksum
              idx <= 0; st <= LOAD;
            end if;
          when LOAD =>
            if u_busy = '0' then
              u_data <= pkt(idx); u_start <= '1'; st <= WAIT_DONE;
            end if;
          when WAIT_DONE =>
            if u_start = '0' and u_busy = '0' then
              if idx = 4 then st <= IDLE; else idx <= idx + 1; st <= LOAD; end if;
            end if;
        end case;
      end if;
    end if;
  end process;
  busy <= '0' when st = IDLE else '1';
end architecture;