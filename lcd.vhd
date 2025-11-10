-- lcd.vhd -- general LCD testing program
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_ARITH.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity lcd is
    Port (
        LCD_DB: out std_logic_vector(7 downto 0); -- DB(7 through 0)
        RS: out std_logic; -- WE
        RW: out std_logic; -- ADR(0)
        CLK: in std_logic; -- GCLK2
        OE: out std_logic; -- OE
        rst: in std_logic; -- Reset (Button)
        ps2d, ps2c: in std_logic; -- PS2 interface
        tecla: out std_logic_vector(7 downto 0) -- Display pressed key
    );
end lcd;

architecture Behavioral of lcd is
    component kb_code
        port (
            clk, reset: in std_logic;
            ps2d, ps2c: in std_logic;
            rd_key_code: in std_logic;
            key_code: out std_logic_vector(7 downto 0);
            kb_buf_empty: out std_logic
        );
    end component;

    type mstate is (
        stFunctionSet,
        stDisplayCtrlSet,
        stDisplayClear,
        stPowerOn_Delay,
        stFunctionSet_Delay,
        stDisplayCtrlSet_Delay,
        stDisplayClear_Delay,
        stInitDne,
        stActWr,
        stCharDelay
    );

    type wstate is (
        stRW,
        stEnable,
        stIdle
    );

    signal clkCount: std_logic_vector(5 downto 0);
    signal activateW: std_logic := '0'; -- Activate Write sequence
    signal count: std_logic_vector(16 downto 0) := (others => '0'); -- Timer for delays
    signal delayOK: std_logic := '0'; -- Signal for delay completion
    signal OneUSClk: std_logic; -- 1 MHz clock signal
    signal stCur: mstate := stPowerOn_Delay; -- LCD control state
    signal stNext: mstate;
    signal stCurW: wstate := stIdle; -- Write control state
    signal stNextW: wstate;
    signal writeDone: std_logic := '0'; -- Indicates completion of a command
    signal rd_key_code: std_logic;
    signal key_read: std_logic_vector(7 downto 0);
    signal key_saved: std_logic_vector(7 downto 0);
    signal kb_empty: std_logic;
    signal contador: unsigned(3 downto 0) := "1011";
    signal gameover: std_logic := '0';

    type LCD_CMDS_T is array(integer range 24 downto 0) of std_logic_vector(9 downto 0);
    signal certo: std_logic_vector(4 downto 0) := "00000";

    signal LCD_CMDS: LCD_CMDS_T := (
        0 => "00"&X"3C", -- Function Set
        1 => "00"&X"0C", -- Display ON, Cursor OFF, Blink OFF
        2 => "00"&X"01", -- Clear Display
        3 => "00"&X"02", -- Return home
        4 => "10"&X"4A", -- Initial greeting: "JOGO DA FORCA"
        5 => "10"&X"4F",
        6 => "10"&X"47",
        7 => "10"&X"4F",
        8 => "10"&X"20", -- Space
        9 => "10"&X"44",
        10 => "10"&X"41",
        11 => "10"&X"20",
        12 => "10"&X"46",
        13 => "10"&X"4F",
        14 => "10"&X"52",
        15 => "10"&X"43",
        16 => "10"&X"41",
        17 => "00"&X"C0", -- Second line
        18 => "10"&X"5F", -- Underscores for secret word
        19 => "10"&X"5F",
        20 => "10"&X"5F",
        21 => "10"&X"5F",
        22 => "10"&X"5F",
        23 => "00"&X"CC",
        24 => "10"&X"35" -- Remaining attempts
    );

    signal lcd_cmd_ptr: integer range 0 to LCD_CMDS'HIGH + 1 := 0;
begin
    leitura: kb_code
        port map(
            CLK => CLK, reset => rst,
            ps2d => ps2d, ps2c => ps2c,
            rd_key_code => rd_key_code,
            key_code => key_read,
            kb_buf_empty => kb_empty
        );

    process(CLK)
    begin
        if (CLK'event and CLK = '1') then
            if (kb_empty = '1') then
                rd_key_code <= '0';
            else
                tecla <= key_read;
                key_saved <= key_read;
                if ((gameover = '0') and (key_saved /= "01001101") and (key_saved /= "01000101")) then
                    contador <= contador - 1;
                end if;
                rd_key_code <= '1';
            end if;
        end if;
    end process;

    -- State machine for LCD
    process(stCur, delayOK, writeDone, lcd_cmd_ptr)
    begin
        case stCur is
            when stPowerOn_Delay =>
                if delayOK = '1' then
                    stNext <= stFunctionSet;
                else
                    stNext <= stPowerOn_Delay;
                end if;
                RS <= LCD_CMDS(lcd_cmd_ptr)(9);
                RW <= LCD_CMDS(lcd_cmd_ptr)(8);
                LCD_DB <= LCD_CMDS(lcd_cmd_ptr)(7 downto 0);
                activateW <= '0';

            when stFunctionSet =>
                RS <= LCD_CMDS(lcd_cmd_ptr)(9);
                RW <= LCD_CMDS(lcd_cmd_ptr)(8);
                LCD_DB <= LCD_CMDS(lcd_cmd_ptr)(7 downto 0);
                activateW <= '1';
                stNext <= stFunctionSet_Delay;

            when stFunctionSet_Delay =>
                RS <= LCD_CMDS(lcd_cmd_ptr)(9);
                RW <= LCD_CMDS(lcd_cmd_ptr)(8);
                LCD_DB <= LCD_CMDS(lcd_cmd_ptr)(7 downto 0);
                activateW <= '0';
                if delayOK = '1' then
                    stNext <= stDisplayCtrlSet;
                else
                    stNext <= stFunctionSet_Delay;
                end if;


            when stDisplayCtrlSet =>
                RS <= LCD_CMDS(lcd_cmd_ptr)(9);
                RW <= LCD_CMDS(lcd_cmd_ptr)(8);
                LCD_DB <= LCD_CMDS(lcd_cmd_ptr)(7 downto 0);
                activateW <= '1';
                stNext <= stDisplayCtrlSet_Delay;

            when stDisplayCtrlSet_Delay =>
                RS <= LCD_CMDS(lcd_cmd_ptr)(9);
                RW <= LCD_CMDS(lcd_cmd_ptr)(8);
                LCD_DB <= LCD_CMDS(lcd_cmd_ptr)(7 downto 0);
                activateW <= '0';
                if delayOK = '1' then
                    stNext <= stDisplayClear;
                else
                    stNext <= stDisplayCtrlSet_Delay;
                end if;

            when stDisplayClear =>
                RS <= LCD_CMDS(lcd_cmd_ptr)(9);
                RW <= LCD_CMDS(lcd_cmd_ptr)(8);
                LCD_DB <= LCD_CMDS(lcd_cmd_ptr)(7 downto 0);
                activateW <= '1';
                stNext <= stDisplayClear_Delay;

            when stDisplayClear_Delay =>
                RS <= LCD_CMDS(lcd_cmd_ptr)(9);
                RW <= LCD_CMDS(lcd_cmd_ptr)(8);
                LCD_DB <= LCD_CMDS(lcd_cmd_ptr)(7 downto 0);
                activateW <= '0';
                if delayOK = '1' then
                    stNext <= stInitDne;
                else
                    stNext <= stDisplayClear_Delay;
                end if;

            when stInitDne =>
                RS <= LCD_CMDS(lcd_cmd_ptr)(9);
                RW <= LCD_CMDS(lcd_cmd_ptr)(8);
                LCD_DB <= LCD_CMDS(lcd_cmd_ptr)(7 downto 0);
                activateW <= '0';
                stNext <= stActWr;

            when stActWr =>
                RS <= LCD_CMDS(lcd_cmd_ptr)(9);
                RW <= LCD_CMDS(lcd_cmd_ptr)(8);
                LCD_DB <= LCD_CMDS(lcd_cmd_ptr)(7 downto 0);
                activateW <= '1';
                stNext <= stCharDelay;

            when stCharDelay =>
                RS <= LCD_CMDS(lcd_cmd_ptr)(9);
                RW <= LCD_CMDS(lcd_cmd_ptr)(8);
                LCD_DB <= LCD_CMDS(lcd_cmd_ptr)(7 downto 0);
                activateW <= '0';
                if delayOK = '1' then
                    stNext <= stInitDne;
                else
                    stNext <= stCharDelay;
                end if;

        end case;
    end process;

    -- Write control state machine
    process(OneUSClk, rst)
    begin
        if OneUSClk = '1' and OneUSClk'event then
            if rst = '1' then
                stCurW <= stIdle;
            else
                stCurW <= stNextW;
            end if;
        end if;
    end process;

    process(stCurW, activateW)
    begin
        case stCurW is
            when stRW =>
                OE <= '0';
                stNextW <= stEnable;

            when stEnable =>
                OE <= '0';
                stNextW <= stIdle;

            when stIdle =>
                OE <= '1';
                if activateW = '1' then
                    stNextW <= stRW;
                else
                    stNextW <= stIdle;
                end if;
        end case;
    end process;

    -- Delay management process
    process(OneUSClk, delayOK)
    begin
        if (OneUSClk = '1' and OneUSClk'event) then
            if delayOK = '1' then
                count <= (others => '0');
            else
                count <= count + 1;
            end if;
        end if;
    end process;

    delayOK <= '1' when (
        (stCur = stPowerOn_Delay and count = "00100111001010010") or -- 20050
        (stCur = stFunctionSet_Delay and count = "00000000000110010") or -- 50
        (stCur = stDisplayCtrlSet_Delay and count = "00000000000110010") or -- 50
        (stCur = stDisplayClear_Delay and count = "00000011001000000") or -- 1600
        (stCur = stCharDelay and count = "11111111111111111") -- Max delay
    ) else '0';

    -- Clock divider for 1 MHz signal
    process(CLK, OneUSClk)
    begin
        if (CLK = '1' and CLK'event) then
            clkCount <= clkCount + 1;
        end if;
    end process;
    OneUSClk <= clkCount(5);

    -- Update the command pointer
    process(OneUSClk)
    begin
        if (OneUSClk = '1' and OneUSClk'event) then
            if ((stNext = stInitDne or stNext = stDisplayCtrlSet or stNext = stDisplayClear) and writeDone = '0') then
                lcd_cmd_ptr <= lcd_cmd_ptr + 1;
            elsif (stCur = stPowerOn_Delay or stNext = stPowerOn_Delay) then
                lcd_cmd_ptr <= 0;
            elsif (writeDone = '1') then
                lcd_cmd_ptr <= 3;
            else
                lcd_cmd_ptr <= lcd_cmd_ptr;
            end if;
        end if;
    end process;

    writeDone <= '1' when (lcd_cmd_ptr = LCD_CMDS'HIGH + 1) else '0';
end Behavioral;
