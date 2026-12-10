----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/03/2026 05:18:53 PM
-- Design Name: 
-- Module Name: lift_FSM - Behavioral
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

entity lift_FSM is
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
end lift_FSM;

architecture Behavioral of lift_FSM is
 type state_t is (IDLE, MOVING_UP, MOVING_DOWN, DOOR_OPEN_S, FAULT_ST);
 signal state       : state_t := IDLE;
 signal last_up     : std_logic := '1';
 signal req_above, req_below, req_here : std_logic;
 signal close_prev  : std_logic := '0';
 signal close_pulse : std_logic;
begin
    process(floor_request, current_floor)
        variable cf : integer range 0 to 3;
    begin
        cf := to_integer(current_floor);
        req_above <= '0';
        req_below <= '0';
        for i in 0 to 3 loop
          if floor_request(i) = '1' and i > cf then req_above <= '1'; end if;
          if floor_request(i) = '1' and i < cf then req_below <= '1'; end if;
        end loop;
    end process;
    req_here <= floor_request(to_integer(current_floor));
    -- Turn the close button into a single pulse
    process(clk)
    begin
      if rising_edge(clk) then close_prev <= close_btn; end if;
    end process;
    close_pulse <= close_btn and not close_prev;
    
      -- The state machine
      process(clk)
      begin
        if rising_edge(clk) then
          if reset = '1' then
            state <= IDLE; last_up <= '1';
          elsif pos_fault = '1' or top_limit = '1' or bottom_limit = '1' then
            state <= FAULT_ST;
          else
            case state is
              when IDLE =>
                if req_here = '1' and at_floor = '1' then
                  state <= DOOR_OPEN_S;
                elsif req_above = '1' and (last_up = '1' or req_below = '0') then
                  state <= MOVING_UP;   last_up <= '1';
                elsif req_below = '1' then
                  state <= MOVING_DOWN; last_up <= '0';
                end if;
              when MOVING_UP =>
                if at_floor = '1' and req_here = '1' then
                  state <= DOOR_OPEN_S;
                elsif at_floor = '1' and req_above = '0' then
                  state <= IDLE;
                end if;
              when MOVING_DOWN =>
                if at_floor = '1' and req_here = '1' then
                  state <= DOOR_OPEN_S;
                elsif at_floor = '1' and req_below = '0' then
                  state <= IDLE;
                end if;
              when DOOR_OPEN_S =>
                if door_done = '1' or close_pulse = '1' then
                  state <= IDLE;
                end if;
              when FAULT_ST =>
                null;                                  -- only reset gets out
            end case;
          end if;
        end if;
      end process;
    
      -- Outputs depend only on the state
      motor_enable  <= '1' when state = MOVING_UP or state = MOVING_DOWN else '0';
      dir_up    <= '1' when state = MOVING_UP   else '0';
      door_open <= '1' when state = DOOR_OPEN_S   else '0';
      clear_request <= '1' when state = DOOR_OPEN_S   else '0';
      fault     <= '1' when state = FAULT_ST    else '0';
      direction <= "01" when state = MOVING_UP else
                   "10" when state = MOVING_DOWN else "00";
    
      -- Next floor the lift will stop at, for the display
      process(state, floor_request, current_floor)
        variable cf, t : integer range 0 to 3;
      begin
        cf := to_integer(current_floor);
        t  := cf;
        if state = MOVING_UP then
          for i in 3 downto 0 loop                     -- lowest requested floor above
            if i > cf and floor_request(i) = '1' then t := i; end if;
          end loop;
        elsif state = MOVING_DOWN then
          for i in 0 to 3 loop                         -- highest requested floor below
            if i < cf and floor_request(i) = '1' then t := i; end if;
          end loop;
        end if;
        target_floor <= to_unsigned(t, 2);
      end process;
end Behavioral;
