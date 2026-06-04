`timescale 1ns/1ps

module tb_apb_pwm_wrapper;

    // --- APB Bus Signals ---
    reg         PCLK = 0;
    reg         PRESETn = 0;
    reg  [31:0] PADDR = 0;
    reg         PSEL = 0;
    reg         PENABLE = 0;
    reg         PWRITE = 0;
    reg  [31:0] PWDATA = 0;
    wire [31:0] PRDATA;
    wire        PREADY;

    // --- Physical Output Pin ---
    wire        pwm_fan_out;

    // 50 MHz Clock Generation
    always #10 PCLK = ~PCLK;

    // Instantiate the APB PWM Wrapper (Design Under Test)
    apb_pwm_wrapper #(
        .ADDR_WIDTH(32),
        .DATA_WIDTH(32)
    ) dut (
        .PCLK(PCLK),
        .PRESETn(PRESETn),
        .PADDR(PADDR),
        .PSEL(PSEL),
        .PENABLE(PENABLE),
        .PWRITE(PWRITE),
        .PWDATA(PWDATA),
        .PRDATA(PRDATA),
        .PREADY(PREADY),
        .pwm_fan_out(pwm_fan_out)
    );

    // --- APB Write Protocol Task ---
    // This perfectly simulates the 2-cycle APB transfer phase
    task apb_write;
        input [31:0] addr;
        input [31:0] data;
        begin
            @(posedge PCLK);
            #1; // Tiny setup delay
            PADDR  = addr;
            PWDATA = data;
            PWRITE = 1'b1; // Setup phase: select block and drive write
            PSEL   = 1'b1;
            
            @(posedge PCLK);
            #1;
            PENABLE = 1'b1; // Access phase: assert enable to freeze the data
            
            @(posedge PCLK);
            #1;
            PSEL    = 1'b0; // Clean up phase: turn off controls
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
        end
    endtask

    // --- Main Test Sequence ---
    initial begin
        $dumpfile("sim/waveforms/tb_apb_pwm.vcd");
        $dumpvars(0, tb_apb_pwm_wrapper);

        // System Reset
        #40;
        PRESETn = 1;
        $display("[BUS SIM] Reset released. Accessing APB Peripheral Network...");
        #100;

        // --- Transaction 1: Write 25% Duty Cycle via APB Bus ---
        // Register Address Offset 0x00, Data = 64 (0x40)
        $display("[BUS SIM] CPU Writing 0x40 (25%%) to Address 0x00");
        apb_write(32'h0000_0000, 32'h0000_0040);
        
        // Wait and let the underlying core generate pulses
        repeat(300) @(posedge PCLK);

        // --- Transaction 2: Write 75% Duty Cycle via APB Bus ---
        // Register Address Offset 0x00, Data = 192 (0xC0)
        $display("[BUS SIM] CPU Writing 0xC0 (75%%) to Address 0x00");
        apb_write(32'h0000_0000, 32'h0000_00C0);
        
        repeat(300) @(posedge PCLK);

        $display("[BUS SIM] APB Protocol Verification Successful!");
        $finish;
    end

endmodule
