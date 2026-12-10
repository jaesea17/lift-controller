----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/01/2026 01:28:10 AM
-- Design Name: 
-- Module Name: requests - Behavioral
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

entity requests is
Port (
        clk, reset: in std_logic;
        hall_input: in std_logic_vector(5 downto 0);
        cabin_input: in std_logic_vector(3 downto 0);
        floor_enable: in std_logic_vector(3 downto 0);
        clear_request: in std_logic;
        clear_floor: in unsigned(1 downto 0);
        hall_calls: out std_logic_vector(5 downto 0);
        floor_request: out std_logic_vector(3 downto 0)
     );
end requests;

architecture Behavioral of requests is
    type floor_map is array (0 to 5) of natural range 0 to 3;
    constant HALL_FLOOR: floor_map:= (0,1,1,2,2,3);
    signal prev_hall, hall_register: std_logic_vector(5 downto 0):= (others => '0');
    signal prev_cabin, cabin_register: std_logic_vector(3 downto 0):= (others => '0');
        
begin
    process(clk)
    begin
        if rising_edge(clk) then
            prev_hall <= hall_input;
            prev_cabin <= cabin_input;
            if reset = '1' then
                hall_register <= (others => '0');
                cabin_register <= (others => '0');
            else
                for i in 0 to 5 loop
                    if hall_input(i) = '1' and prev_hall(i) = '0' and floor_enable(HALL_FLOOR(i)) = '1' then
                        hall_register(i) <= '1';
                    end if;
                    if clear_request = '1' and HALL_FLOOR(i) = to_integer(clear_floor) then
                        hall_register(i) <= '0'; 
                    end if;
                end loop;
                for f in 0 to 3 loop
                    if cabin_input(f) = '1' and prev_cabin(f) = '0' and floor_enable(f) = '1' then
                        cabin_register(f) <= '1';
                    end if;
                    if clear_request = '1' and f = to_integer(clear_floor) then
                        cabin_register(f) <= '0'; 
                    end if; 
                end loop;
            end if;
        end if;
    end process;
    
    hall_calls <= hall_register;
    floor_request(0) <= cabin_register(0) or hall_register(0);
    floor_request(1) <= cabin_register(1) or hall_register(1) or hall_register(2);
    floor_request(2) <= cabin_register(2) or hall_register(3) or hall_register(4);
    floor_request(3) <= cabin_register(3) or hall_register(5);
end Behavioral;
