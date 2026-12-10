----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/02/2026 03:54:44 PM
-- Design Name: 
-- Module Name: position - Behavioral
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

entity position is
Port (
        clk,reset : in std_logic;
        sensors : in std_logic_vector(3 downto 0);
        current_floor : out unsigned(1 downto 0);
        at_floor : out std_logic;
        pos_fault : out std_logic
     );
end position;

architecture Behavioral of position is
    signal floor_register : unsigned(1 downto 0) := "00";
    signal fault_register : std_logic := '0';
    signal init_done : std_logic := '0';
    
begin
    process(clk) 
        variable new_floor : integer range 0 to 3;
        variable valid : boolean;
    begin
        if rising_edge(clk) then
            if reset = '1' then
                floor_register <= "00";
                fault_register <= '0';
                init_done <= '0';
            else
                valid := true;
                new_floor := to_integer(floor_register);
                case sensors is
                    when "0001" => new_floor := 0;
                    when "0010" => new_floor := 1;
                    when "0100" => new_floor := 2;
                    when "1000" => new_floor := 3;
                    when "0000" => valid := false;                     -- between floors
                    when others => valid := false; fault_register <= '1';     -- 2+ sensors on
                end case;
                if valid then
                  if init_done = '1' and abs(new_floor - to_integer(floor_register)) > 1 then
                    fault_register <= '1';                                  -- skipped a floor
                  end if;
                  floor_register   <= to_unsigned(new_floor, 2);
                  init_done <= '1';
                end if;
            end if; 
        end if;
    end process;
    current_floor <= floor_register;
    at_floor  <= '1' when sensors = "0001" or sensors = "0010" or
                          sensors = "0100" or sensors = "1000" else '0';
    pos_fault <= fault_register;
end Behavioral;
