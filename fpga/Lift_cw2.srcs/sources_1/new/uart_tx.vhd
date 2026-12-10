----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/05/2026 08:10:24 PM
-- Design Name: 
-- Module Name: uart_tx - Behavioral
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

entity uart_tx is
  generic ( CLKS_PER_BIT : natural := 10417 );        -- 9600 baud at 100 MHz
  port ( clk, rst : in  std_logic;
         start    : in  std_logic;                     -- pulse: send 'data'
         data     : in  std_logic_vector(7 downto 0);
         tx       : out std_logic;
         busy     : out std_logic );
end entity;

architecture rtl of uart_tx is
  type st_t is (IDLE, START_BIT, DATA_BITS, STOP_BIT);
  signal st      : st_t := IDLE;
  signal clk_cnt : natural range 0 to CLKS_PER_BIT - 1 := 0;
  signal bit_idx : natural range 0 to 7 := 0;
  signal shreg   : std_logic_vector(7 downto 0) := (others => '0');
  signal tx_r    : std_logic := '1';
begin
  process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        st <= IDLE; tx_r <= '1';
      else
        case st is
          when IDLE =>
            tx_r <= '1';
            if start = '1' then
              shreg <= data; clk_cnt <= 0; st <= START_BIT;
            end if;
          when START_BIT =>
            tx_r <= '0';
            if clk_cnt = CLKS_PER_BIT - 1 then
              clk_cnt <= 0; bit_idx <= 0; st <= DATA_BITS;
            else
              clk_cnt <= clk_cnt + 1;
            end if;
          when DATA_BITS =>
            tx_r <= shreg(bit_idx);                    -- lowest bit first
            if clk_cnt = CLKS_PER_BIT - 1 then
              clk_cnt <= 0;
              if bit_idx = 7 then st <= STOP_BIT; else bit_idx <= bit_idx + 1; end if;
            else
              clk_cnt <= clk_cnt + 1;
            end if;
          when STOP_BIT =>
            tx_r <= '1';
            if clk_cnt = CLKS_PER_BIT - 1 then
              clk_cnt <= 0; st <= IDLE;
            else
              clk_cnt <= clk_cnt + 1;
            end if;
        end case;
      end if;
    end if;
  end process;
  tx   <= tx_r;
  busy <= '0' when st = IDLE else '1';
end architecture;