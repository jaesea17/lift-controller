----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/07/2026 12:43:30 AM
-- Design Name: 
-- Module Name: uart_rx - Behavioral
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


-- uart_rx.vhd
-- Receives one byte from a UART line (9600 baud, 8N1 at 100 MHz).
-- Waits for the start bit, moves to the middle of it, then samples
-- every data bit in its centre. 'valid' pulses for one clock when a
-- byte with a correct stop bit has arrived.

library ieee;
use ieee.std_logic_1164.all;

entity uart_rx is
  generic ( CLKS_PER_BIT : natural := 10417 );       -- 100 MHz / 9600
  port ( clk, rst : in  std_logic;
         rx       : in  std_logic;                    -- serial line in
         data     : out std_logic_vector(7 downto 0); -- received byte
         valid    : out std_logic );                  -- one-clock pulse: new byte
end entity;

architecture rtl of uart_rx is
  type st_t is (IDLE, START_BIT, DATA_BITS, STOP_BIT);
  signal st      : st_t := IDLE;
  signal rx_sync : std_logic_vector(1 downto 0) := "11";   -- line idles high
  signal clk_cnt : natural range 0 to CLKS_PER_BIT - 1 := 0;
  signal bit_idx : natural range 0 to 7 := 0;
  signal shreg   : std_logic_vector(7 downto 0) := (others => '0');

  -- Tell Vivado these two flip-flops are a synchroniser (place them close together)
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of rx_sync : signal is "TRUE";
begin
  process(clk)
  begin
    if rising_edge(clk) then
      rx_sync <= rx_sync(0) & rx;          -- two-flip-flop synchroniser
      valid   <= '0';                      -- default: no new byte

      if rst = '1' then
        st <= IDLE;
      else
        case st is
          when IDLE =>
            if rx_sync(1) = '0' then       -- falling edge: start bit begins
              clk_cnt <= 0;
              st <= START_BIT;
            end if;

          when START_BIT =>                -- check the middle of the start bit
            if clk_cnt = CLKS_PER_BIT / 2 then
              clk_cnt <= 0;
              if rx_sync(1) = '0' then     -- still low: a real start bit
                bit_idx <= 0;
                st <= DATA_BITS;
              else                         -- just a glitch: ignore it
                st <= IDLE;
              end if;
            else
              clk_cnt <= clk_cnt + 1;
            end if;

          when DATA_BITS =>                -- sample each bit in its centre
            if clk_cnt = CLKS_PER_BIT - 1 then
              clk_cnt <= 0;
              shreg(bit_idx) <= rx_sync(1);          -- lowest bit arrives first
              if bit_idx = 7 then
                st <= STOP_BIT;
              else
                bit_idx <= bit_idx + 1;
              end if;
            else
              clk_cnt <= clk_cnt + 1;
            end if;

          when STOP_BIT =>
            if clk_cnt = CLKS_PER_BIT - 1 then
              clk_cnt <= 0;
              st <= IDLE;
              if rx_sync(1) = '1' then     -- good stop bit: byte accepted
                valid <= '1';
              end if;
            else
              clk_cnt <= clk_cnt + 1;
            end if;
        end case;
      end if;
    end if;
  end process;

  data <= shreg;
end architecture;