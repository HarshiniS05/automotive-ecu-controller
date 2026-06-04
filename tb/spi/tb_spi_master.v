// tb_spi_master.v — FINAL FIXED testbench
// Fix: slave drives MISO ONLY on negedge sclk, no pre-drive before first clock
// Expected: EEPROM rx=0xBE, display rx=0xD4
`timescale 1ns/1ps

module tb_spi_master;

parameter CLK_PERIOD = 20;

reg        clk    = 0;
reg        rst_n  = 0;
reg        start  = 0;
reg  [7:0] tx_data = 0;
reg        cs_sel  = 0;
wire [7:0] rx_data;
wire       done, busy, sclk, mosi;
wire       cs_eeprom, cs_display;
reg        miso = 0;

always #(CLK_PERIOD/2) clk = ~clk;

spi_master #(
    .CLK_FREQ  (50_000_000),
    .SPI_FREQ  (1_000_000),
    .CPOL      (0),
    .CPHA      (0),
    .DATA_WIDTH(8)
) dut (
    .clk       (clk),
    .rst_n     (rst_n),
    .start     (start),
    .tx_data   (tx_data),
    .cs_sel    (cs_sel),
    .rx_data   (rx_data),
    .done      (done),
    .busy      (busy),
    .sclk      (sclk),
    .mosi      (mosi),
    .miso      (miso),
    .cs_eeprom (cs_eeprom),
    .cs_display(cs_display)
);

// ── Send task ─────────────────────────────────────────────
task spi_send;
    input [7:0] data;
    input       sel;
    begin
        @(posedge clk); #1;
        tx_data = data;
        cs_sel  = sel;
        @(posedge clk); #1;
        start = 1;
        @(posedge clk); #1;
        start = 0;
        @(posedge done);
        @(posedge clk);
        $display("[SPI] Sent 0x%02X  rx=0x%02X  cs_eeprom=%0b  cs_display=%0b",
                  data, rx_data, cs_eeprom, cs_display);
        repeat(5) @(posedge clk);
    end
endtask

// ── EEPROM slave model (0xBE) ─────────────────────────────
// KEY FIX: drive MISO only on negedge sclk — no pre-drive
// In Mode 0: master samples on posedge, slave must change on negedge
// All 8 bits driven on negedge sclk[0..7]
reg [7:0] eeprom_byte;
integer   eb;
always @(negedge cs_eeprom) begin
    eeprom_byte = 8'hBE;
    // Drive bit7 on first negedge after CS, then bit6..bit0 on each subsequent negedge
    for (eb = 7; eb >= 0; eb = eb - 1) begin
        @(negedge sclk);
        #1; // tiny delay — ensure MISO stable before posedge sample
        miso = eeprom_byte[eb];
    end
    @(posedge cs_eeprom); // wait for CS deassert
    miso = 0;
end

// ── Display slave model (0xD4) ────────────────────────────
reg [7:0] disp_byte;
integer   db;
always @(negedge cs_display) begin
    disp_byte = 8'hD4;
    for (db = 7; db >= 0; db = db - 1) begin
        @(negedge sclk);
        #1;
        miso = disp_byte[db];
    end
    @(posedge cs_display);
    miso = 0;
end

// ── Monitors ──────────────────────────────────────────────
always @(posedge done) begin
    if (rx_data === 8'hBE || rx_data === 8'hD4)
        $display("[PASS] rx_data=0x%02X correct at %0t ns", rx_data, $time);
    else
        $display("[FAIL] rx_data=0x%02X UNEXPECTED at %0t ns", rx_data, $time);
end

// ── Main test ─────────────────────────────────────────────
initial begin
    $dumpfile("tb_spi.vcd");
    $dumpvars(0, tb_spi_master);
    repeat(10) @(posedge clk);
    rst_n = 1;
    $display("[TB] Reset released");
    repeat(5) @(posedge clk);

    $display("\n--- Test 1: 0xE1 to EEPROM  expect rx=0xBE ---");
    spi_send(8'hE1, 1'b0);

    $display("\n--- Test 2: 0x57 to display  expect rx=0xD4 ---");
    spi_send(8'h57, 1'b1);

    $display("\n--- Test 3: 0xE4 to EEPROM  expect rx=0xBE ---");
    spi_send(8'hE4, 1'b0);

    $display("\n--- Test 4: 0x64 to display  expect rx=0xD4 ---");
    spi_send(8'h64, 1'b1);

    #5000;
    $display("\n=== ALL TESTS DONE ===");
    $finish;
end

initial begin #2_000_000; $display("[TIMEOUT]"); $finish; end

endmodule
