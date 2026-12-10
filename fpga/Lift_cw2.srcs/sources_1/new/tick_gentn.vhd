----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 11/29/2026 08:50:47 PM
-- Design Name: 
-- Module Name: tick_gentn - Behavioral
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
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity tick_gentn is
generic (MAX_COUNT: natural := 99_999);
Port (
        clk: in std_logic;
        rst: in std_logic;
        tick: out std_logic
     );
end tick_gentn;

architecture Behavioral of tick_gentn is
    signal count : natural range 0 to MAX_COUNT:= 0;
   
begin
    process(clk)
    begin
        if rising_edge(clk) then
            tick <= '0';
            if rst = '1' then
                count <= 0;
            elsif count = MAX_COUNT then
                tick <= '1';
                count <= 0;
            else
                count <= count + 1;
            end if;
        end if;
    end process;
   
end Behavioral;
