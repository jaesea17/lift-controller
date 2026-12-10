----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 11/29/2026 10:27:01 PM
-- Design Name: 
-- Module Name: debounce - Behavioral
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

entity debounce is
generic ( STBL_MS: natural:= 10);
Port (
        clk: in std_logic;
        tick_1ms: in std_logic;
        data_in: in std_logic;
        data_out: out std_logic
     );
end debounce;

architecture Behavioral of debounce is
    signal count: natural range 0 to STBL_MS:= 0;
    signal state: std_logic:= '0';
    signal sync: std_logic_vector(1 downto 0):= "00";
    
begin
    process(clk)
    begin
        if rising_edge(clk) then
            sync(1) <= sync(0);
            sync(0) <= data_in;
            if sync(1) = state then
                count <= 0;
            elsif tick_1ms = '1' then
                if count = STBL_MS - 1 then
                    state <= sync(1);
                else
                    count <= count + 1;    
                end if;
            end if;
        end if;
    end process;
    
    data_out <= state;

end Behavioral;
