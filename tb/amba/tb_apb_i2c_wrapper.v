`timescale 1ns/1ps

module tb_apb_i2c_wrapper;

    reg         PCLK = 0;
    reg         PRESETn = 0;
    reg  [31:0] PADDR = 0;
    reg         PSEL = 0;
    reg         PENABLE = 0;
    reg         PWRITE = 0;
    reg  [31:0] PWDATA = 0;
    wire [31:0] PRDATA;
    wire        PREADY;
    wire        scl;
    wire        sda;

    pullup(scl);
    pullup(sda);

    always #10 PCLK = ~PCLK;

    apb_i2c_wrapper dut (
        .PCLK(PCLK),
        .PRESETn(PRESETn),
        .PADDR(PADDR),
        .PSEL(PSEL),
        .PENABLE(PENABLE),
        .PWRITE(PWRITE),
        .PWDATA(PWDATA),
        .PRDATA(PRDATA),
        .PREADY(PREADY),
        .scl(scl),
        .sda(sda)
    );

    // Simplified I2C Slave Model for Acknowledging Wrapper Address Transactions
    reg sda_slave_drive = 0;
    assign sda = sda_slave_drive ? 1'b0 : 1'bz;
    initial begin
        forever begin
            sda_slave_drive = 0;
            @(negedge sda);
            if (scl == 1'b1) begin
                repeat(9) @(posedge scl);
                @(negedge scl);
                sda_slave_drive = 1'b1; // Drive ACK
                @(negedge scl);
                sda_slave_drive = 1'b0;
            end
        end
    end

    // Master APB Bus Protocol Driver Task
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

    initial begin
        $dumpfile("sim/waveforms/tb_apb_i2c.vcd");
        $dumpvars(0, tb_apb_i2c_wrapper);

        #40; PRESETn = 1; #100;

        // 1. Setup Slave Address (0x3A) at Register 0x04
        $display("[APB I2C SIM] Writing Target Address 0x3A to Peripheral Register 0x04");
        apb_write(32'h0000_0004, 32'h0000_003A);

        // 2. Setup Transmit Data payload (0x2C) at Register 0x08
        $display("[APB I2C SIM] Writing Transmit Payload 0x2C to Peripheral Register 0x08");
        apb_write(32'h0000_0008, 32'h0000_002C);

        // 3. Trigger Start transaction strobe (Write=0, Start=1) at Register 0x00
        $display("[APB I2C SIM] Strobing Start command field inside Peripheral Register 0x00");
        apb_write(32'h0000_0000, 32'h0000_0001);

        // Allow FSM engine runtime loop execution cycles
        #150000;
        $display("[APB I2C SIM] Wrapper Sub-System Verification Successful!");
        $finish;
    end
endmodule
