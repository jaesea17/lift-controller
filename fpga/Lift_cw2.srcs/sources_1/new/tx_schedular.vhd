----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/05/2026 09:20:03 PM
-- Design Name: 
-- Module Name: tx_schedular - Behavioral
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

entity tx_scheduler is
  port ( clk, rst, tick_200ms : in  std_logic;
         status_a, status_b   : in  std_logic_vector(7 downto 0);
         reply_req            : in  std_logic;           -- Level 3
         reply_type, reply_a, reply_b : in std_logic_vector(7 downto 0);
         tx                   : out std_logic );
end entity;

architecture rtl of tx_scheduler is
  signal last_a, last_b : std_logic_vector(7 downto 0) := (others => '1');
  signal status_pending, reply_pending : std_logic := '0';
  signal r_t, r_a, r_b, p_t, p_a, p_b : std_logic_vector(7 downto 0) := (others => '0');
  signal send     : std_logic := '0';
  signal ptx_busy : std_logic;
begin
  ptx: entity work.packet_tx
    port map (clk => clk, rst => rst, send => send, ptype => p_t, pa => p_a,
              pb => p_b, busy => ptx_busy, tx => tx);

  process(clk)
  begin
    if rising_edge(clk) then
      send <= '0';
      if rst = '1' then
        status_pending <= '1'; reply_pending <= '0';
      else
        if tick_200ms = '1' or status_a /= last_a or status_b /= last_b then
          status_pending <= '1';
        end if;
        if reply_req = '1' then
          reply_pending <= '1';
          r_t <= reply_type; r_a <= reply_a; r_b <= reply_b;
        end if;
        if ptx_busy = '0' and send = '0' then
          if reply_pending = '1' then
            p_t <= r_t; p_a <= r_a; p_b <= r_b;
            send <= '1'; reply_pending <= '0';
          elsif status_pending = '1' then
            p_t <= x"01"; p_a <= status_a; p_b <= status_b;
            send <= '1'; status_pending <= '0';
            last_a <= status_a; last_b <= status_b;
          end if;
        end if;
      end if;
    end if;
  end process;
end architecture;