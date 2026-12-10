----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/07/2026 12:44:03 AM
-- Design Name: 
-- Module Name: packet_rx - Behavioral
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


-- packet_rx.vhd
-- Collects received bytes into 5-byte packets:
--   [0xAA] [type] [data A] [data B] [checksum = type xor A xor B]
-- 'pkt_valid' pulses for one clock when a packet with a correct
-- checksum is complete. A half-received packet is thrown away if
-- no byte arrives for 10 ms, so one lost byte can't jam the receiver.

library ieee;
use ieee.std_logic_1164.all;

entity packet_rx is
  port ( clk, rst, tick_1ms : in  std_logic;
         byte_in       : in  std_logic_vector(7 downto 0);
         byte_valid    : in  std_logic;
         ptype, pa, pb : out std_logic_vector(7 downto 0);
         pkt_valid     : out std_logic );
end entity;

architecture rtl of packet_rx is
  signal idx     : natural range 0 to 4 := 0;     -- which byte we expect next
  signal t, a, b : std_logic_vector(7 downto 0) := (others => '0');
  signal timeout : natural range 0 to 10 := 0;    -- ms since the last byte
begin
  process(clk)
  begin
    if rising_edge(clk) then
      pkt_valid <= '0';                            -- default: no packet

      if rst = '1' then
        idx <= 0;
        timeout <= 0;

      elsif byte_valid = '1' then
        timeout <= 0;
        case idx is
          when 0 => if byte_in = x"AA" then idx <= 1; end if;   -- wait for start
          when 1 => t <= byte_in; idx <= 2;                     -- type
          when 2 => a <= byte_in; idx <= 3;                     -- data A
          when 3 => b <= byte_in; idx <= 4;                     -- data B
          when 4 =>                                             -- checksum
            if byte_in = (t xor a xor b) then
              ptype <= t; pa <= a; pb <= b;
              pkt_valid <= '1';
            end if;                                             -- bad: dropped
            idx <= 0;
        end case;

      elsif tick_1ms = '1' and idx /= 0 then       -- part-way through a packet
        if timeout = 10 then
          idx <= 0;                                -- gave up on this packet
          timeout <= 0;
        else
          timeout <= timeout + 1;
        end if;
      end if;
    end if;
  end process;
end architecture;