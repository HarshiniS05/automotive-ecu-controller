// tb_uart_top_final.v — verified testbench for uart_obd.v
// Expected console output:
//   Test 1: [RX MON] TX byte = 0x73  (coolant 75C)
//   Test 2: [RX MON] TX byte = 0xC4  (RPM 2500 low byte)
//   Test 3: [PASS] clear_dtc + [RX MON] TX byte = 0x44
`timescale 1us/1ns

module tb_uart_top;

// At timescale 1us/1ns:
//   50 MHz clock  → period = 0.02 us  → half period = 0.01 us
//   9600 baud     → bit period = 1,000,000/9600 = 104.166 us
parameter real CLK_HALF   = 0.01;       // 10 ns half-period in us units
parameter real BIT_PERIOD = 104.166;    // 1 bit at 9600 baud in us

reg        clk   = 0;
reg        rst_n = 0;
reg        rx    = 1;    // UART idle = HIGH — must initialise, not Z
wire       tx;
integer    i;
reg [7:0]  rx_data_mon;

// 50 MHz clock
always #(CLK_HALF) clk = ~clk;

// ── DUT ────────────────────────────────────────────────────
uart_obd #(
    .CLK_FREQ (50_000_000),
    .BAUD_RATE(9600)
) dut (
    .clk        (clk),
    .rst_n      (rst_n),
    .rx         (rx),
    .tx         (tx),
    .engine_temp(8'd75),    // 75 + 40 = 115 = 0x73 expected
    .rpm        (16'd2500), // low byte 0xC4 expected
    .dtc_code_0 (8'hE1),
    .dtc_code_1 (8'hE2),
    .dtc_valid  (1'b1),
    .clear_dtc  (),
    .crash_event(1'b0),
    .crash_speed(8'd0),
    .crash_temp (8'd0),
    .crash_rpm  (16'd0)
);

// ── Send byte task ─────────────────────────────────────────
// UART format: start(LOW) D0 D1 D2 D3 D4 D5 D6 D7 stop(HIGH)
// D0 = LSB sent first
task send_byte;
    input [7:0] b;
    integer j;
    begin
        $display("[TB] Sending 0x%02X at %0t us", b, $time);
        rx = 0;               // start bit
        #(BIT_PERIOD);
        for (j = 0; j < 8; j = j+1) begin
            rx = b[j];        // LSB first: j=0 sends bit 0
            #(BIT_PERIOD);
        end
        rx = 1;               // stop bit
        #(BIT_PERIOD);
        #(BIT_PERIOD * 2);    // inter-byte gap
    end
endtask

// ── TX monitor ─────────────────────────────────────────────
// Decodes bytes from tx pin — must also be LSB first
// tx sends: start(LOW) → D0 D1 D2 D3 D4 D5 D6 D7 → stop(HIGH)
// We sample each bit and assign to rx_data_mon[i]: bit i = D_i
initial begin
    forever begin
        @(negedge tx);              // detect start bit (tx falls LOW)

        // Skip start bit + land at centre of first data bit
        #(BIT_PERIOD * 1.5);

        rx_data_mon = 8'h00;
        for (i = 0; i < 8; i = i+1) begin
            rx_data_mon[i] = tx;    // LSB first: i=0 captures D0
            #(BIT_PERIOD);
        end
        // Now at stop bit — just display result
        $display("[RX MON] TX byte = 0x%02X  (%0d)  at %0t us",
                 rx_data_mon, rx_data_mon, $time);
    end
end

// ── Monitor clear_dtc ──────────────────────────────────────
always @(posedge dut.clear_dtc)
    $display("[PASS] clear_dtc pulsed at %0t us", $time);

// ── Main test sequence ─────────────────────────────────────
initial begin
    $dumpfile("tb_uart.vcd");
    $dumpvars(0, tb_uart_top);

    #10;
    rst_n = 1;
    $display("[TB] Reset released");
    #(BIT_PERIOD * 5);

    // ── Test 1: coolant temperature ────────────────────────
    // Command: 01 05
    // engine_temp = 75, OBD encoding = 75 + 40 = 115 = 0x73
    $display("\n=== Test 1: 01 05  (engine_temp=75) expect 0x73 ===");
    send_byte(8'h01);
    send_byte(8'h05);
    #(BIT_PERIOD * 60);

    // ── Test 2: RPM ────────────────────────────────────────
    // Command: 01 0C
    // rpm = 2500 = 0x09C4, low byte = 0xC4
    $display("\n=== Test 2: 01 0C  (rpm=2500) expect 0xC4 ===");
    send_byte(8'h01);
    send_byte(8'h0C);
    #(BIT_PERIOD * 60);

    // ── Test 3: clear DTCs ─────────────────────────────────
    // Command: 04 (any second byte)
    // Expected: 0x44 ACK + clear_dtc pulse
    $display("\n=== Test 3: 04 00  (clear DTC) expect 0x44 ===");
    send_byte(8'h04);
    send_byte(8'h00);
    #(BIT_PERIOD * 100);

    $display("\n=== ALL TESTS DONE ===");
    $finish;
end

// Timeout
initial begin
    #(BIT_PERIOD * 2000);
    $display("[TIMEOUT]");
    $finish;
end

endmodule
