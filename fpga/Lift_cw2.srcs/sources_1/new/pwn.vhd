----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 11/30/2026 04:27:10 PM
-- Design Name: 
-- Module Name: pwn - Behavioral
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

entity pwm is
Port (
        clk,reset,enable: in std_logic;
        duty: in unsigned(6 downto 0);
        pwm_out: out std_logic
     );
end pwm;

architecture Behavioral of pwm is
    signal prescale: natural range 0 to 999:= 0;
    signal count: natural range 0 to 99:= 0;
begin
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                prescale <= 0;
                count <= 0;
            elsif prescale = 999 then
                prescale <= 0;
                if count = 99 then
                    count <= 0;
                else
                    count <= count + 1;
                end if;
            else
                prescale <= prescale + 1;
            end if;        
        end if;
    end process;
    
    pwm_out <= '1' when enable = '1' and count < to_integer(duty) else '0';
end Behavioral;
