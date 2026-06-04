`timescale 1ns/1ps

module tb_pwm_gen;
    reg clk = 0;
    reg rst_n = 0;
    reg [7:0] duty_cycle = 0;
    wire pwm_out;

    // 50 MHz clock (20ns period -> 10ns half-period)
    always #10 clk = ~clk;

    // Instantiate the Core IP
    pwm_gen #(
        .RESOLUTION(8)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .duty_cycle(duty_cycle),
        .pwm_out(pwm_out)
    );

    initial begin
        // Tell iverilog to create the VCD waveform file
        $dumpfile("sim/waveforms/tb_pwm.vcd");
        $dumpvars(0, tb_pwm_gen);

        // Reset the system
        #50;
        rst_n = 1;
        $display("[SIM] System Reset");

        // --- Test 1: 25% Duty Cycle ---
        // 25% of 256 is 64. The signal should be HIGH 25% of the time.
        duty_cycle = 8'd64;
        $display("[SIM] Setting duty cycle to 25%% (64/255)");
        #10000; // Wait and let it generate pulses

        // --- Test 2: 75% Duty Cycle ---
        // 75% of 256 is 192. The signal should be HIGH 75% of the time.
        duty_cycle = 8'd192;
        $display("[SIM] Setting duty cycle to 75%% (192/255)");
        #10000;

        $display("[SIM] Simulation Complete!");
        $finish;
    end
endmodule
