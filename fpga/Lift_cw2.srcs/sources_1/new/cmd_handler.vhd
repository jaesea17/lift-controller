----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/07/2026 12:46:48 AM
-- Design Name: 
-- Module Name: cmd_handler - Behavioral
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


-- cmd_handler.vhd
-- Acts on each valid packet from the PIC and holds the configuration
-- registers. Every write is range-checked: the PIC validates too, but
-- the FPGA never trusts its inputs blindly.
--
-- Commands from the PIC:
--   0x10 floor request   A = floor 0-3
--   0x11 door close
--   0x12 sensor update   A = DIP floor sensors (bit 0 = floor 1)
--   0x20 write register  A = address, B = value   -> reply 0x30 ACK / 0x31 NACK
--   0x21 read register   A = address              -> reply 0x22 (A = address, B = value)
--
-- Registers:
--   0x00 door-open time (s)  valid 2-10,  default 5
--   0x01 motor speed (%)     valid 30-100, default 70
--   0x02 floor enable mask   valid 1-15,  default 15 (all floors)

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity cmd_handler is
  port ( clk, rst      : in  std_logic;
         pkt_valid     : in  std_logic;
         ptype, pa, pb : in  std_logic_vector(7 downto 0);
         cabin_pulse   : out std_logic_vector(3 downto 0);  -- one-clock floor request
         close_pulse   : out std_logic;                     -- one-clock door close
         sensors       : out std_logic_vector(3 downto 0);  -- latest DIP sensor state
         door_time     : out unsigned(7 downto 0);
         speed         : out unsigned(6 downto 0);
         floor_en      : out std_logic_vector(3 downto 0);
         reply_req     : out std_logic;                     -- one-clock: send a reply
         reply_type, reply_a, reply_b : out std_logic_vector(7 downto 0) );
end entity;

architecture rtl of cmd_handler is
  signal door_r  : unsigned(7 downto 0) := to_unsigned(5, 8);
  signal speed_r : unsigned(6 downto 0) := to_unsigned(70, 7);
  signal fen_r   : std_logic_vector(3 downto 0) := "1111";
  signal sens_r  : std_logic_vector(3 downto 0) := "0000";
begin
  process(clk)
    variable v : integer range 0 to 255;
  begin
    if rising_edge(clk) then
      cabin_pulse <= "0000";                       -- defaults: no pulses
      close_pulse <= '0';
      reply_req   <= '0';

      if rst = '1' then
        door_r  <= to_unsigned(5, 8);
        speed_r <= to_unsigned(70, 7);
        fen_r   <= "1111";
        sens_r  <= "0000";

      elsif pkt_valid = '1' then
        v := to_integer(unsigned(pb));
        case ptype is

          when x"10" =>                            -- floor request
            if unsigned(pa) <= 3 then
              cabin_pulse(to_integer(unsigned(pa(1 downto 0)))) <= '1';
            end if;

          when x"11" =>                            -- door close
            close_pulse <= '1';

          when x"12" =>                            -- sensor update
            sens_r <= pa(3 downto 0);

          when x"20" =>                            -- write register
            reply_req  <= '1';
            reply_a    <= x"20";                   -- which command we answer
            reply_b    <= pa;                      -- which register
            reply_type <= x"31";                   -- NACK unless accepted below
            case pa is
              when x"00" =>
                if v >= 2 and v <= 10 then
                  door_r <= unsigned(pb);  reply_type <= x"30";
                end if;
              when x"01" =>
                if v >= 30 and v <= 100 then
                  speed_r <= to_unsigned(v, 7);  reply_type <= x"30";
                end if;
              when x"02" =>
                if v >= 1 and v <= 15 then
                  fen_r <= pb(3 downto 0);  reply_type <= x"30";
                end if;
              when others => null;                 -- unknown address: NACK
            end case;

          when x"21" =>                            -- read register
            reply_req  <= '1';
            reply_type <= x"22";
            reply_a    <= pa;
            case pa is
              when x"00"  => reply_b <= std_logic_vector(door_r);
              when x"01"  => reply_b <= '0' & std_logic_vector(speed_r);
              when x"02"  => reply_b <= "0000" & fen_r;
              when others => reply_b <= x"00";
            end case;

          when others => null;                     -- unknown command: ignore
        end case;
      end if;
    end if;
  end process;

  door_time <= door_r;
  speed     <= speed_r;
  floor_en  <= fen_r;
  sensors   <= sens_r;
end architecture;