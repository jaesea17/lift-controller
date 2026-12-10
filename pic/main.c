/*
 * main.c  -  Level 3: in-cabin controller (PIC18F45K20)
 *
 * Two-way link with the FPGA over UART (9600 baud, 8N1):
 *   FPGA -> PIC : status packets every change / 200 ms, ACK / NACK, register values
 *   PIC -> FPGA : floor requests, door close, DIP floor sensors, register read / write
 *
 * Packet format: [0xAA] [type] [data A] [data B] [checksum = type ^ A ^ B]
 *
 * Buttons:          Normal mode        Settings menu
 *   B1              call floor 1       + increase value
 *   B2              call floor 2       - decrease value
 *   B3              call floor 3       next setting
 *   B4              call floor 4       previous setting
 *   B5              close door         save (validate + send)
 *   B6              open menu          exit
 */

#define _XTAL_FREQ 16000000UL      // 16 MHz internal oscillator

#include <xc.h>
#include <stdint.h>
#include <stdio.h>
#include "config.h"

/* =====================================================================
 *  PIN ASSIGNMENTS  -  CHANGE THESE TO MATCH YOUR WIRING
 *  (change both the LAT/PORT line and the TRIS line for each signal)
 * ===================================================================== */

/* LCD, 4-bit mode, write only */
#define LCD_RS          LATBbits.LATB5
#define LCD_RW          LATBbits.LATB6
#define LCD_E           LATBbits.LATB4
#define LCD_D4          LATBbits.LATB0
#define LCD_D5          LATBbits.LATB1
#define LCD_D6          LATBbits.LATB2
#define LCD_D7          LATBbits.LATB3

#define LCD_RS_TRIS     TRISBbits.TRISB5
#define LCD_RW_TRIS     TRISBbits.TRISB6
#define LCD_E_TRIS      TRISBbits.TRISB4
#define LCD_D4_TRIS     TRISBbits.TRISB0
#define LCD_D5_TRIS     TRISBbits.TRISB1
#define LCD_D6_TRIS     TRISBbits.TRISB2
#define LCD_D7_TRIS     TRISBbits.TRISB3

/* Door LEDs and buzzer */
#define LED_RED         LATDbits.LATD0     // L_1: door closed
#define LED_GREEN       LATDbits.LATD1     // L_2: door open
#define BUZZER          LATDbits.LATD2     // BZ_1

#define LED_RED_TRIS    TRISDbits.TRISD0
#define LED_GREEN_TRIS  TRISDbits.TRISD1
#define BUZZER_TRIS     TRISDbits.TRISD2


/* Six buttons (inputs) */
#define BTN1            PORTAbits.RA0
#define BTN2            PORTAbits.RA1
#define BTN3            PORTAbits.RA2
#define BTN4            PORTAbits.RA3
#define BTN5            PORTAbits.RA4
#define BTN6            PORTAbits.RA5
#define BTN1_TRIS       TRISAbits.TRISA0
#define BTN2_TRIS       TRISAbits.TRISA1
#define BTN3_TRIS       TRISAbits.TRISA2
#define BTN4_TRIS       TRISAbits.TRISA3
#define BTN5_TRIS       TRISAbits.TRISA4
#define BTN6_TRIS       TRISAbits.TRISA5

/* DIP switch floor sensors (inputs), DP_1 = floor 1 */
#define DP1             PORTCbits.RC0
#define DP2             PORTCbits.RC1
#define DP3             PORTCbits.RC2
#define DP4             PORTCbits.RC3
#define DP1_TRIS        TRISCbits.TRISC0
#define DP2_TRIS        TRISCbits.TRISC1
#define DP3_TRIS        TRISCbits.TRISC2
#define DP4_TRIS        TRISCbits.TRISC3

/* What a pin reads when a button is pressed / a DIP switch is ON.
 * 1 = wired with pull-down resistors (as on the PCB), 0 = pull-ups */
#define BTN_PRESSED_LEVEL   0
#define DIP_ON_LEVEL        1

/* =====================================================================
 *  PROTOCOL
 * ===================================================================== */

#define PKT_STATUS  0x01           // FPGA -> PIC: lift status
#define CMD_FLOOR   0x10           // PIC -> FPGA: floor request
#define CMD_CLOSE   0x11           // PIC -> FPGA: door close
#define CMD_SENS    0x12           // PIC -> FPGA: DIP floor sensors
#define CMD_WRITE   0x20           // PIC -> FPGA: write register
#define CMD_READ    0x21           // PIC -> FPGA: read register
#define RPL_VALUE   0x22           // FPGA -> PIC: register value
#define RPL_ACK     0x30           // FPGA -> PIC: write accepted
#define RPL_NACK    0x31           // FPGA -> PIC: write rejected

/* =====================================================================
 *  SETTINGS (FPGA configuration registers 0x00 - 0x02)
 * ===================================================================== */

#define NPARAM 3
const char   *pname[NPARAM] = {"Door time", "Lift speed", "Floors on"};
const uint8_t vmin[NPARAM]  = {2, 30, 1};       // valid range, checked before sending
const uint8_t vmax[NPARAM]  = {10, 100, 15};
const uint8_t emax[NPARAM]  = {20, 100, 15};    // how far the user can scroll
const uint8_t vstep[NPARAM] = {1, 5, 1};        // + / - step size
uint8_t value[NPARAM]       = {5, 70, 15};      // last values confirmed by the FPGA

/* =====================================================================
 *  GLOBAL STATE
 * ===================================================================== */

#define MODE_NORMAL   0
#define MODE_MENU     1
#define MODE_SUMMARY  2

uint8_t  mode = MODE_NORMAL;
uint8_t  param = 0;                // setting being edited
uint8_t  edit = 0;                 // value shown in the menu (not saved yet)

uint8_t  status_a = 0, status_b = 0;
uint8_t  status_new = 0;           // 1 = screen needs redrawing
uint8_t  link_ok = 0;              // 1 = status packets are arriving
uint8_t  sync_needed = 0;          // 1 = read the settings from the FPGA
uint8_t  last_door = 0;

uint16_t last_rx = 0;              // time of the last status packet
uint16_t beep_until = 0;
uint8_t  msg_active = 0;           // a temporary message is on row 3
uint16_t msg_until = 0;
uint16_t summary_until = 0;

/* =====================================================================
 *  MILLISECOND TIMER (Timer0)
 * ===================================================================== */

volatile uint16_t ms_ticks = 0;

uint16_t millis(void)
{
    uint16_t t;
    INTCONbits.GIE = 0;
    t = ms_ticks;
    INTCONbits.GIE = 1;
    return t;
}

/* =====================================================================
 *  UART RECEIVE BUFFER AND INTERRUPT
 *  (XC8 v1.x: write "void interrupt isr(void)" instead)
 * ===================================================================== */

#define RXBUF 32
volatile uint8_t rxbuf[RXBUF];
volatile uint8_t rx_head = 0, rx_tail = 0;

void __interrupt() isr(void)
{
    if (INTCONbits.TMR0IF) {               // 1 ms tick
        INTCONbits.TMR0IF = 0;
        TMR0L = 6;
        ms_ticks++;
    }
    if (PIR1bits.RCIF) {                   // byte received
        if (RCSTAbits.OERR) { RCSTAbits.CREN = 0; RCSTAbits.CREN = 1; }
        rxbuf[rx_head] = RCREG;
        rx_head = (rx_head + 1) % RXBUF;
    }
}

/* =====================================================================
 *  UART
 * ===================================================================== */

void uart_init(void)
{
    TRISCbits.TRISC6 = 0;                  // RC6 = TX to FPGA
    TRISCbits.TRISC7 = 1;                  // RC7 = RX from FPGA
    SPBRG  = 103;                          // 9600 baud at 16 MHz
    SPBRGH = 0;
    TXSTAbits.BRGH    = 1;
    BAUDCONbits.BRG16 = 0;
    TXSTAbits.SYNC = 0;
    RCSTAbits.SPEN = 1;
    TXSTAbits.TXEN = 1;
    RCSTAbits.CREN = 1;
    PIE1bits.RCIE  = 1;
}

void uart_putc(uint8_t b)
{
    while (!PIR1bits.TXIF);
    TXREG = b;
}

void send_packet(uint8_t t, uint8_t a, uint8_t b)
{
    uart_putc(0xAA);
    uart_putc(t);
    uart_putc(a);
    uart_putc(b);
    uart_putc(t ^ a ^ b);
}

/* Returns 1 when a complete packet with a correct checksum is ready */
uint8_t get_packet(uint8_t *t, uint8_t *a, uint8_t *b)
{
    static uint8_t idx = 0, pt, pa, pb;
    uint8_t c;

    while (rx_tail != rx_head) {
        c = rxbuf[rx_tail];
        rx_tail = (rx_tail + 1) % RXBUF;
        switch (idx) {
            case 0: if (c == 0xAA) idx = 1; break;
            case 1: pt = c; idx = 2; break;
            case 2: pa = c; idx = 3; break;
            case 3: pb = c; idx = 4; break;
            case 4:
                idx = 0;
                if (c == (uint8_t)(pt ^ pa ^ pb)) {
                    *t = pt; *a = pa; *b = pb;
                    return 1;
                }
                break;
        }
    }
    return 0;
}

/* =====================================================================
 *  LCD (HD44780, 4-bit mode, R/W held low)
 * ===================================================================== */

void lcd_nibble(uint8_t n)
{
    LCD_D4 = n & 1;
    LCD_D5 = (n >> 1) & 1;
    LCD_D6 = (n >> 2) & 1;
    LCD_D7 = (n >> 3) & 1;
    LCD_E = 1;
    __delay_us(1);
    LCD_E = 0;
    __delay_us(50);
}

void lcd_write(uint8_t b, uint8_t rs)
{
    LCD_RS = rs;
    lcd_nibble(b >> 4);
    lcd_nibble(b & 0x0F);
}

void lcd_cmd(uint8_t c)
{
    lcd_write(c, 0);
    if (c <= 0x03) __delay_ms(2);
}

void lcd_goto(uint8_t row, uint8_t col)
{
    static const uint8_t base[4] = {0x00, 0x40, 0x10, 0x50};   // 16x4 rows
    lcd_cmd(0x80 | (base[row] + col));
}

/* Writes a whole row, padded with spaces to 16 characters */
void lcd_line(uint8_t row, const char *s)
{
    uint8_t n = 0;
    lcd_goto(row, 0);
    while (*s && n < 16) { lcd_write(*s++, 1); n++; }
    while (n < 16)       { lcd_write(' ', 1); n++; }
}

void lcd_init(void)
{
    LCD_RW = 0;
    LCD_RS = 0;
    LCD_E  = 0;
    __delay_ms(50);
    lcd_nibble(0x03); __delay_ms(5);
    lcd_nibble(0x03); __delay_us(200);
    lcd_nibble(0x03); __delay_us(200);
    lcd_nibble(0x02);
    lcd_cmd(0x28);
    lcd_cmd(0x0C);
    lcd_cmd(0x06);
    lcd_cmd(0x01);
}

/* =====================================================================
 *  SMALL HELPERS
 * ===================================================================== */

void beep(uint16_t ms)
{
    BUZZER = 1;
    beep_until = millis() + ms;
}

/* Shows a message on row 3 for a while */
void show_msg(const char *s, uint16_t ms)
{
    lcd_line(3, s);
    msg_active = 1;
    msg_until = millis() + ms;
}

/* Writes a floor mask as "1 2 - 4" (8 characters) */
void fmt_floors(uint8_t mask, char *s)
{
    uint8_t f;
    for (f = 0; f < 4; f++) {
        s[f * 2]     = (mask & (1 << f)) ? (char)('1' + f) : '-';
        s[f * 2 + 1] = ' ';
    }
    s[8] = '\0';
}

/* Writes a setting's value with its unit */
void fmt_value(uint8_t p, uint8_t v, char *s)
{
    if (p == 0)      sprintf(s, "%u s", v);
    else if (p == 1) sprintf(s, "%u %%", v);
    else             fmt_floors(v, s);
}

uint8_t read_buttons(void)                 // bit 0 = B1 ... bit 5 = B6
{
    uint8_t m = (BTN1) | (BTN2 << 1) | (BTN3 << 2) | (BTN4 << 3) | (BTN5 << 4) | (BTN6 << 5);
    if (!BTN_PRESSED_LEVEL) m ^= 0x3F;
    return m;
}

uint8_t read_sensors(void)                 // bit 0 = floor 1 ... bit 3 = floor 4
{
    uint8_t m = (DP1) | (DP2 << 1) | (DP3 << 2) | (DP4 << 3);
    if (!DIP_ON_LEVEL) m ^= 0x0F;
    return m;
}

/* =====================================================================
 *  STATUS FROM THE FPGA
 *  data A: [7] fault | [6] door | [5:4] direction | [3:2] target | [1:0] current
 *  data B: [6:4] fault code | [3:0] floors with requests waiting
 * ===================================================================== */

void handle_status(uint8_t a, uint8_t b)
{
    uint8_t door = (a >> 6) & 1;

    if (door != last_door) beep(150);      // door opened or closed
    last_door = door;

    if (a != status_a || b != status_b) status_new = 1;
    status_a = a;
    status_b = b;
    last_rx = millis();

    if (!link_ok) {                        // link has just come up
        link_ok = 1;
        status_new = 1;
        sync_needed = 1;
    }
}

uint8_t lift_idle(void)                    // stopped, door shut, no fault
{
    return ((status_a >> 4) & 0x03) == 0 && !((status_a >> 6) & 1) && !((status_a >> 7) & 1);
}

void show_status(void)
{
    char line[17];
    char fl[9];
    uint8_t cur   = (status_a & 0x03) + 1;
    uint8_t tgt   = ((status_a >> 2) & 0x03) + 1;
    uint8_t dir   = (status_a >> 4) & 0x03;
    uint8_t door  = (status_a >> 6) & 0x01;
    uint8_t fault = (status_a >> 7) & 0x01;
    uint8_t code  = (status_b >> 4) & 0x07;

    sprintf(line, "Floor:%u   To:%u", cur, tgt);
    lcd_line(0, line);

    if (dir == 1)      lcd_line(1, "Going UP");
    else if (dir == 2) lcd_line(1, "Going DOWN");
    else               lcd_line(1, "Stopped");

    lcd_line(2, door ? "Door: OPEN" : "Door: CLOSED");

    if (!msg_active) {                     // don't overwrite a message
        if (!fault) {
            fmt_floors(status_b & 0x0F, fl);
            sprintf(line, "Calls: %s", fl);
            lcd_line(3, line);
        }
        else if (code == 1) lcd_line(3, "FAULT: SENSOR");
        else if (code == 2) lcd_line(3, "FAULT: LIMIT SW");
        else                lcd_line(3, "FAULT");
    }

    LED_GREEN = door;
    LED_RED   = !door;
}

/* =====================================================================
 *  TALKING TO THE CONFIGURATION REGISTERS
 * ===================================================================== */

/* Waits up to 100 ms for a reply packet. Status packets that arrive
 * meanwhile are still handled. Returns 1 if a reply arrived. */
uint8_t wait_reply(uint8_t *rt, uint8_t *ra, uint8_t *rb)
{
    uint8_t t, a, b;
    uint16_t start = millis();

    while ((uint16_t)(millis() - start) < 100) {
        if (get_packet(&t, &a, &b)) {
            if (t == PKT_STATUS) handle_status(a, b);
            else { *rt = t; *ra = a; *rb = b; return 1; }
        }
    }
    return 0;
}

/* Writes a register. Returns 1 = ACK, 2 = NACK, 0 = no reply after 3 tries */
uint8_t write_reg(uint8_t addr, uint8_t val)
{
    uint8_t attempt, t, a, b;

    for (attempt = 0; attempt < 3; attempt++) {
        send_packet(CMD_WRITE, addr, val);
        while (wait_reply(&t, &a, &b)) {
            if (a == CMD_WRITE && b == addr) {
                if (t == RPL_ACK)  return 1;
                if (t == RPL_NACK) return 2;
            }
        }
    }
    return 0;
}

/* Reads a register. Returns 1 if it worked */
uint8_t read_reg(uint8_t addr, uint8_t *val)
{
    uint8_t attempt, t, a, b;

    for (attempt = 0; attempt < 3; attempt++) {
        send_packet(CMD_READ, addr, 0);
        while (wait_reply(&t, &a, &b)) {
            if (t == RPL_VALUE && a == addr) { *val = b; return 1; }
        }
    }
    return 0;
}

/* Reads all three settings so the PIC and FPGA agree. Returns 1 if all worked */
uint8_t sync_settings(void)
{
    uint8_t p, v, ok = 1;
    for (p = 0; p < NPARAM; p++) {
        if (read_reg(p, &v)) value[p] = v;
        else ok = 0;
    }
    return ok;
}

uint8_t valid(uint8_t p, uint8_t v)
{
    return (v >= vmin[p]) && (v <= vmax[p]);
}

/* =====================================================================
 *  SCREENS FOR THE SETTINGS MENU
 * ===================================================================== */

void show_menu(void)
{
    char line[17];
    char val[10];
    const char *n = pname[param];
    uint8_t i = 4;

    line[0] = (char)('1' + param);         // "1/3 Door time"
    line[1] = '/';
    line[2] = '3';
    line[3] = ' ';
    while (*n && i < 16) line[i++] = *n++;
    line[i] = '\0';
    lcd_line(0, line);

    fmt_value(param, edit, val);
    sprintf(line, "Value: %s", val);
    lcd_line(1, line);

    if (param == 0)      lcd_line(2, "Range: 2 - 10 s");
    else if (param == 1) lcd_line(2, "Range: 30 - 100%");
    else                 lcd_line(2, "At least 1 floor");

    lcd_line(3, "B5 save  B6 exit");
    msg_active = 0;
}

void show_summary(void)
{
    char line[17];
    char fl[9];

    lcd_line(0, "Current settings");
    sprintf(line, "Door time: %u s", value[0]);
    lcd_line(1, line);
    sprintf(line, "Speed: %u %%", value[1]);
    lcd_line(2, line);
    fmt_floors(value[2], fl);
    sprintf(line, "Floors: %s", fl);
    lcd_line(3, line);
}

/* =====================================================================
 *  BUTTONS
 * ===================================================================== */

void normal_buttons(uint8_t pressed)
{
    uint8_t f;
    char line[17];

    for (f = 0; f < 4; f++) {                          // B1-B4: floor requests
        if (pressed & (1 << f)) {
            if (!link_ok)                 show_msg("No FPGA link", 1500);
            else if ((status_a >> 7) & 1) show_msg("Lift in fault", 1500);
            else if (!(value[2] & (1 << f))) {
                sprintf(line, "Floor %u is off", f + 1);
                show_msg(line, 1500);
                beep(300);
            }
            else {
                send_packet(CMD_FLOOR, f, 0);
                beep(30);
            }
        }
    }

    if (pressed & 0x10) {                              // B5: close door
        send_packet(CMD_CLOSE, 0, 0);
        beep(30);
    }

    if (pressed & 0x20) {                              // B6: settings menu
        if (!link_ok) {
            show_msg("No FPGA link", 1500);
        }
        else if (!lift_idle()) {
            show_msg("Stop lift first", 1500);
            beep(300);
        }
        else {
            lcd_cmd(0x01);
            lcd_line(1, "Reading");
            lcd_line(2, "settings...");
            sync_settings();                           // make sure values are current
            mode  = MODE_MENU;
            param = 0;
            edit  = value[0];
            show_menu();
        }
    }
}

void menu_buttons(uint8_t pressed)
{
    uint8_t r;

    if (pressed & 0x01) {                              // B1: +
        if ((uint16_t)edit + vstep[param] <= emax[param]) edit += vstep[param];
        else edit = emax[param];
        show_menu();
    }
    if (pressed & 0x02) {                              // B2: -
        if (edit >= vstep[param]) edit -= vstep[param];
        else edit = 0;
        show_menu();
    }
    if (pressed & 0x04) {                              // B3: next setting
        param = (param + 1) % NPARAM;
        edit = value[param];
        show_menu();
    }
    if (pressed & 0x08) {                              // B4: previous setting
        param = (param + NPARAM - 1) % NPARAM;
        edit = value[param];
        show_menu();
    }
    if (pressed & 0x10) {                              // B5: save
        if (!valid(param, edit)) {
            show_msg("Out of range!", 2000);           // rejected by the PIC
            beep(400);
        }
        else {
            lcd_line(3, "Saving...");
            r = write_reg(param, edit);
            if (r == 1)      { value[param] = edit; show_msg("Saved!", 1500); beep(60); }
            else if (r == 2) { show_msg("FPGA rejected", 2000); beep(400); }
            else             { show_msg("No reply - retry", 2000); beep(400); }
        }
    }
    if (pressed & 0x20) {                              // B6: exit
        mode = MODE_SUMMARY;
        summary_until = millis() + 2500;
        msg_active = 0;
        show_summary();                                // show the updated settings
    }
}

/* =====================================================================
 *  MAIN
 * ===================================================================== */

void main(void)
{
    uint8_t  t, a, b;
    uint8_t  btn, btn_prev = 0, pressed;
    uint8_t  sens, sens_prev = 0xFF, sens_sent = 0xFF;
    uint16_t now, last_scan = 0, last_sens_tx = 0;

    /* Clock: 16 MHz internal oscillator */
    OSCCON = 0x70;
    while (!OSCCONbits.IOFS);

    /* All pins digital */
    ANSEL  = 0x00;
    ANSELH = 0x00;

    /* Outputs */
    LCD_RS_TRIS = 0; LCD_RW_TRIS = 0; LCD_E_TRIS = 0;
    LCD_D4_TRIS = 0; LCD_D5_TRIS = 0; LCD_D6_TRIS = 0; LCD_D7_TRIS = 0;
    LED_RED_TRIS = 0; LED_GREEN_TRIS = 0; BUZZER_TRIS = 0;
    LED_RED = 1; LED_GREEN = 0; BUZZER = 0;

    /* Inputs */
    BTN1_TRIS = 1; BTN2_TRIS = 1; BTN3_TRIS = 1;
    BTN4_TRIS = 1; BTN5_TRIS = 1; BTN6_TRIS = 1;
    DP1_TRIS = 1; DP2_TRIS = 1; DP3_TRIS = 1; DP4_TRIS = 1;

    /* Timer0: 1 ms interrupt */
    T0CON = 0xC3;
    TMR0L = 6;
    INTCONbits.TMR0IF = 0;
    INTCONbits.TMR0IE = 1;

    lcd_init();
    uart_init();

    INTCONbits.PEIE = 1;
    INTCONbits.GIE  = 1;

    lcd_line(0, "Lift controller");
    lcd_line(1, "Waiting for FPGA");

    while (1) {
        /* 1. Status packets from the FPGA */
        if (get_packet(&t, &a, &b) && t == PKT_STATUS) handle_status(a, b);

        now = millis();

        /* 2. Timers: buzzer, temporary messages, summary screen */
        if (BUZZER && (int16_t)(now - beep_until) >= 0) BUZZER = 0;

        if (msg_active && (int16_t)(now - msg_until) >= 0) {
            msg_active = 0;
            if (mode == MODE_MENU) lcd_line(3, "B5 save  B6 exit");
            else status_new = 1;
        }

        if (mode == MODE_SUMMARY && (int16_t)(now - summary_until) >= 0) {
            mode = MODE_NORMAL;
            status_new = 1;
        }

        /* 3. Link lost: no status for 1 second */
        if (link_ok && (uint16_t)(now - last_rx) > 1000) {
            link_ok = 0;
            if (mode == MODE_NORMAL) lcd_line(3, "!! LINK LOST !!");
        }

        /* 4. Read the settings when the link first comes up */
        if (sync_needed && mode == MODE_NORMAL) {
            sync_needed = 0;
            sync_settings();
        }

        /* 5. Redraw the status screen when something changed */
        if (mode == MODE_NORMAL && status_new && link_ok) {
            status_new = 0;
            show_status();
        }

        /* 6. Every 10 ms: DIP sensors and buttons */
        if ((uint16_t)(now - last_scan) >= 10) {
            last_scan = now;

            /* Sensors: accept a reading once it is the same twice in a row,
             * send it on change and every 200 ms */
            sens = read_sensors();
            if (sens == sens_prev &&
                (sens != sens_sent || (uint16_t)(now - last_sens_tx) >= 200)) {
                send_packet(CMD_SENS, sens, 0);
                sens_sent = sens;
                last_sens_tx = now;
            }
            sens_prev = sens;

            /* Buttons: act on new presses only */
            btn = read_buttons();
            pressed = btn & (uint8_t)~btn_prev;
            btn_prev = btn;

            if (pressed) {
                if (mode == MODE_NORMAL)    normal_buttons(pressed);
                else if (mode == MODE_MENU) menu_buttons(pressed);
            }
        }
    }
}