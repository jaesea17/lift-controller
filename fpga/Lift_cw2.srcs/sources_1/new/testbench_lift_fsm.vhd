----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/03/2026 06:23:31 PM
-- Design Name: 
-- Module Name: testbench_lift_fsm - Behavioral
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

entity testbench_lift_fsm is
--  Port ( );
end testbench_lift_fsm;

architecture Behavioral of testbench_lift_fsm is
    component lift_FSM is
        Port (
             clk, reset : in  std_logic;
             current_floor : in  unsigned(1 downto 0);
             at_floor : in  std_logic;
             floor_request : in  std_logic_vector(3 downto 0);
             pos_fault : in  std_logic;
             top_limit : in  std_logic;
             bottom_limit : in  std_logic;
             door_done : in  std_logic;
             close_btn : in  std_logic;
             motor_enable : out std_logic;
             dir_up : out std_logic;
             door_open : out std_logic;
             clear_request : out std_logic;
             fault : out std_logic;
             direction : out std_logic_vector(1 downto 0);
             target_floor : out unsigned(1 downto 0)
        ); 
    end component;
     signal clk : std_logic := '0'; 
     signal reset : std_logic := '1';
     signal current_floor : unsigned(1 downto 0) := "00";
     signal at_floor : std_logic := '1';
     signal floor_request : std_logic_vector(3 downto 0) := "0000";
     signal pos_fault : std_logic := '0';
     signal top_limit : std_logic := '0';
     signal bottom_limit : std_logic := '0';
     signal door_done : std_logic := '0';
     signal close_btn : std_logic := '0';
     signal motor_enable : std_logic;
     signal dir_up : std_logic;
     signal door_open : std_logic;
     signal clear_request : std_logic;
     signal fault : std_logic;
     signal direction : std_logic_vector(1 downto 0);
     signal target_floor : unsigned(1 downto 0);
begin
    
    clk <= not clk after 5 ns;      -- 100 MHz clock: flips every 5 ns
    L1: lift_FSM port map(
        clk,reset,current_floor,at_floor,floor_request,pos_fault,top_limit,
        bottom_limit,door_done,close_btn,motor_enable,dir_up,door_open,
        clear_request,fault,direction,target_floor
    );
    stim: process
      begin
        wait for 50 ns;  reset <= '0';
    
        -- Test 1: at floor 1, someone requests floor 3
        floor_request <= "0100";  wait for 50 ns;
        assert motor_enable = '1' and dir_up = '1' report "T1: should move up" severity error;
    
        -- Test 2: pass floor 2 without stopping
        at_floor <= '0'; wait for 30 ns;
        current_floor <= "01"; at_floor <= '1'; wait for 30 ns;
        assert motor_enable = '1' report "T2: should not stop at floor 2" severity error;
        at_floor <= '0'; wait for 30 ns;
    
        -- Test 3: arrive at floor 3, door opens
        current_floor <= "10"; at_floor <= '1'; wait for 10 ns;
        assert door_open = '1' and motor_enable = '0' report "T3: door should open" severity error;
        floor_request <= "0000";                  -- the requests module would clear this
    
        -- Test 4: door timer runs out, back to idle
        door_done <= '1'; wait for 20 ns; door_done <= '0'; wait for 20 ns;
        assert door_open = '0' and motor_enable = '0' report "T4: should be idle" severity error;
    
        -- Test 5: top limit switch causes a fault
        top_limit <= '1'; wait for 20 ns;
        assert fault = '1' and motor_enable = '0' report "T5: should be in fault" severity error;
    
        report "Testbench finished";
        wait;                                 -- stop here forever
      end process;
end Behavioral;
