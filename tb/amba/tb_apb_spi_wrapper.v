`timescale 1ns/1ps

module tb_apb_spi_wrapper;

    reg         PCLK = 0;
    reg         PRESETn = 0;
    reg  [31:0] PADDR = 0;
    reg         PSEL = 0;
    reg         PENABLE = 0;
    reg         PWRITE = 0;
    reg  [31:0] PWDATA = 0;
    wire [31:0] PRDATA;
    wire        PREADY;

    wire        spi_sclk;
    wire        spi_mosi;
    wire        spi_cs_eeprom;
    wire        spi_cs_display;

    always #10 PCLK = ~PCLK;

    apb_spi_wrapper dut (
        .PCLK(PCLK),
        .PRESETn(PRESETn),
        .PADDR(PADDR),
        .PSEL(PSEL),
        .PENABLE(PENABLE),
        .PWRITE(PWRITE),
        .PWDATA(PWDATA),
        .PRDATA(PRDATA),
        .PREADY(PREADY),
        .spi_sclk(spi_sclk),
        .spi_mosi(spi_mosi),
        .spi_miso(spi_mosi), // Hardware loopback linkage
        .spi_cs_eeprom(spi_cs_eeprom),
        .spi_cs_display(spi_cs_display)
    );

    task apb_write;
        input [31:0] addr;
        input [31:0] data;
        begin
            @(posedge PCLK); #1;
            PADDR = addr; PWDATA = data; PWRITE = 1'b1; PSEL = 1'b1;
            @(posedge PCLK); #1;
            PENABLE = 1'b1;
            @(posedge PCLK); #1;
            PSEL = 1'b0; PENABLE = 1'b0; PWRITE = 1'b0;
        end
    endtask

    task apb_read;
        input  [31:0] addr;
        output [31:0] data;
        begin
            @(posedge PCLK); #1;
            PADDR = addr; PWRITE = 1'b0; PSEL = 1'b1;
            @(posedge PCLK); #1;
            PENABLE = 1'b1;
            @(posedge PCLK); #1;
            data = PRDATA;
            PSEL = 1'b0; PENABLE = 1'b0;
        end
    endtask

    reg [31:0] read_val;

    initial begin
        $dumpfile("sim/waveforms/tb_apb_spi.vcd");
        $dumpvars(0, tb_apb_spi_wrapper);

        #40; PRESETn = 1; #100;

        // 1. Write data byte '0xD3' to SPI TX Buffer register (0x04)
        $display("[SPI BUS SIM] Writing Data Payload 0xD3 to Register 0x04...");
        apb_write(32'h0000_0004, 32'h0000_00D3);

        // 2. Pulse start strobe and target device 0 (EEPROM) inside Control register (0x00)
        $display("[SPI BUS SIM] Strobing SPI Engine Start Field for EEPROM logging...");
        apb_write(32'h0000_0000, 32'h0000_0001); // Bit 0 = 1 (start), Bit 1 = 0 (EEPROM CS channel)

        #20000;

        // 3. Collect shift results from peripheral buffer output register
        apb_read(32'h0000_0008, read_val);

        if (read_val[7:0] == 8'hD3)
            $display("[PASS] SPI APB Loopback Successful! Received: 0x%02X", read_val[7:0]);
        else
            $display("[FAIL] SPI Loopback Miscompare! Got: 0x%02X", read_val[7:0]);

        $finish;
    end
endmodule
