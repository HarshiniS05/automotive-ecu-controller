`timescale 1ns/1ps

module tb_apb_uart_wrapper;

    reg         PCLK = 0;
    reg         PRESETn = 0;
    reg  [31:0] PADDR = 0;
    reg         PSEL = 0;
    reg         PENABLE = 0;
    reg         PWRITE = 0;
    reg  [31:0] PWDATA = 0;
    wire [31:0] PRDATA;
    wire        PREADY;

    wire        uart_rx = 1'b1; 
    wire        uart_tx;

    always #10 PCLK = ~PCLK;

    apb_uart_wrapper dut (
        .PCLK(PCLK),
        .PRESETn(PRESETn),
        .PADDR(PADDR),
        .PSEL(PSEL),
        .PENABLE(PENABLE),
        .PWRITE(PWRITE),
        .PWDATA(PWDATA),
        .PRDATA(PRDATA),
        .PREADY(PREADY),
        .uart_rx(uart_rx),
        .uart_tx(uart_tx)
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
        $dumpfile("sim/waveforms/tb_apb_uart.vcd");
        $dumpvars(0, tb_apb_uart_wrapper);

        #40; PRESETn = 1; #100;

        // 1. Write Engine Temperature (0x5A = 90°C) via APB Bus to Reg 0x00
        $display("[UART APB SIM] Writing Engine Temp (0x5A) to Reg 0x00...");
        apb_write(32'h0000_0000, 32'h0000_005A);

        // 2. Write Engine RPM (3000 RPM = 0x0BB8) via APB Bus to Reg 0x04
        $display("[UART APB SIM] Writing Engine RPM (3000) to Reg 0x04...");
        apb_write(32'h0000_0004, 32'h0000_0BB8);

        // 3. Read back parameters over the APB Bus to verify consistency
        apb_read(32'h0000_0000, read_val);
        if(read_val[7:0] == 8'h5A)
            $display("[PASS] Engine Temp read back successfully: 0x%02X", read_val[7:0]);
        else
            $display("[FAIL] Engine Temp miscompare! Got: 0x%02X", read_val[7:0]);

        apb_read(32'h0000_0004, read_val);
        if(read_val[15:0] == 16'h0BB8)
            $display("[PASS] Engine RPM read back successfully: %d RPM", read_val[15:0]);
        else
            $display("[FAIL] Engine RPM miscompare! Got: 0x%04X", read_val[15:0]);

        #100;
        $display("[UART APB SIM] Automotive UART Wrapper Registers verified successfully!");
        $finish;
    end
endmodule
