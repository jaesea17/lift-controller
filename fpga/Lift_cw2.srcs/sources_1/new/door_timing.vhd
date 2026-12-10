----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/03/2026 04:54:13 PM
-- Design Name: 
-- Module Name: door_timing - Behavioral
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


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity door_timing is
 Port (
        clk, reset: in std_logic;
        run : std_logic;
        tick_100ms : in std_logic;
        door_timer : in unsigned(7 downto 0);
        done : out std_logic
     );
end door_timing;

architecture Behavioral of door_timing is
    signal count : natural range 0 to 4095  := 0;
    signal done_copy : std_logic;
    
begin
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' or run = '0' then
                count <= 0;
            elsif tick_100ms = '1' and done_copy = '0' then
                count <= count + 1;
            end if;
        end if;
    end process;
    
    done_copy <= '1' when count >= to_integer(door_timer) * 10 else '0';
    done <= done_copy;
end Behavioral;
