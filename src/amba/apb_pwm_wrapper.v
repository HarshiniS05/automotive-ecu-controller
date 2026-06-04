// src/amba/apb_pwm_wrapper.v
// APB interface shell for the PWM Generator
module apb_pwm_wrapper #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32
)(
    // --- APB Bus Interface ---
    input  wire                  PCLK,
    input  wire                  PRESETn,
    input  wire [ADDR_WIDTH-1:0] PADDR,
    input  wire                  PSEL,     // 1 = Processor is talking to PWM
    input  wire                  PENABLE,  // 1 = Execute the transaction
    input  wire                  PWRITE,   // 1 = Write, 0 = Read
    input  wire [DATA_WIDTH-1:0] PWDATA,
    output reg  [DATA_WIDTH-1:0] PRDATA,
    output wire                  PREADY,   // 1 = Done

    // --- External Hardware Pins ---
    output wire                  pwm_fan_out
);

    // APB requires us to say when we are ready. Our logic is instant, 
    // so we have zero wait states. Always ready!
    assign PREADY = 1'b1;

    // The internal register that holds the duty cycle
    reg [7:0] duty_cycle_reg;

    // --- APB WRITE LOGIC ---
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            duty_cycle_reg <= 8'd0; // Fan off by default
        end else begin
            // If selected, enabled, and writing...
            if (PSEL && PENABLE && PWRITE) begin
                // Check the memory address. Offset 0x00 is our Duty Cycle Register
                if (PADDR[7:0] == 8'h00) begin
                    duty_cycle_reg <= PWDATA[7:0]; 
                end
            end
        end
    end

    // --- APB READ LOGIC ---
    always @(*) begin
        PRDATA = 32'd0; // Default to 0
        // If selected and reading...
        if (PSEL && !PWRITE) begin
            if (PADDR[7:0] == 8'h00) begin
                PRDATA = {24'd0, duty_cycle_reg}; // Pad to 32 bits
            end
        end
    end

    // --- INSTANTIATE THE CORE IP ---
    pwm_gen #(
        .RESOLUTION(8)
    ) u_pwm_core (
        .clk       (PCLK),
        .rst_n     (PRESETn),
        .duty_cycle(duty_cycle_reg), // Wired directly to our APB register
        .pwm_out   (pwm_fan_out)     // Goes out to the physical ECU pin
    );

endmodule
