// src/pwm/pwm_gen.v
// 8-bit PWM Generator
module pwm_gen #(
    parameter RESOLUTION = 8
)(
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire [RESOLUTION-1:0] duty_cycle,
    output reg                   pwm_out
);

    reg [RESOLUTION-1:0] counter;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            counter <= 0;
            pwm_out <= 0;
        end else begin
            // Free-running counter from 0 to 255
            counter <= counter + 1;
            
            // If the counter is less than our threshold, output HIGH
            if (counter < duty_cycle)
                pwm_out <= 1'b1;
            else
                pwm_out <= 1'b0;
        end
    end

endmodule
