----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/03/2026 11:20:24 PM
-- Design Name: 
-- Module Name: seg7_mux - Behavioral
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

entity seg7_mux is
Port (
        clk, tick_1ms : in  std_logic;
        d3, d2, d1, d0 : in  unsigned(3 downto 0);   -- d3 = leftmost digit
        seg : out std_logic_vector(6 downto 0);  -- g f e d c b a
        an : out std_logic_vector(3 downto 0)
     );
end seg7_mux;

architecture Behavioral of seg7_mux is
    signal selc : unsigned(1 downto 0) := "00";
    signal val : unsigned(3 downto 0);
begin
    process(clk)
  begin
    if rising_edge(clk) then
      if tick_1ms = '1' then 
        selc <= selc + 1; 
      end if;
    end if;
  end process;

  with selc select val <= d0 when "00", d1 when "01", d2 when "10", d3 when others;
  with selc select an  <= "1110" when "00", "1101" when "01",
                         "1011" when "10", "0111" when others;

  with val select seg <=
    "1000000" when "0000",  -- 0
    "1111001" when "0001",  -- 1
    "0100100" when "0010",  -- 2
    "0110000" when "0011",  -- 3
    "0011001" when "0100",  -- 4
    "0010010" when "0101",  -- 5
    "0000010" when "0110",  -- 6
    "1111000" when "0111",  -- 7
    "0000000" when "1000",  -- 8
    "0010000" when "1001",  -- 9
    "1000001" when "1010",  -- U
    "0100001" when "1011",  -- d
    "0111111" when "1100",  -- -
    "0001110" when "1101",  -- F
    "1111111" when others;  -- blank

end Behavioral;
