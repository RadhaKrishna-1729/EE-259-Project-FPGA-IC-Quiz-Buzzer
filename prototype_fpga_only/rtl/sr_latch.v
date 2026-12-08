`timescale 1ns / 1ps

module sr_flip_flop_enabled (
    input clk,
    input Enable,
    input S,
    input R,
    output reg Q,
    output Q_bar
);

    // Initial state for simulation
    initial Q = 1'b0;

    assign Q_bar = ~Q;

    // Trigger on the rising edge of the clock
    always @(posedge clk) begin
        // Only update state if Enable is high
        if (Enable == 1'b1) begin
            if (R == 1'b1) begin
                Q <= 1'b0;      // Reset.  FIX: reset wins, also when S=1 at the same time.
                                // (was: S=1 and R=1 -> Q <= 1'bx. Synthesis turns that "x" into
                                //  a random 0/1, so reset pressed while a rank was being set
                                //  left random ranks behind.)
            end
            else if (S == 1'b1) begin
                Q <= 1'b1;      // Set
            end
            // If S=0 and R=0, Q retains its previous value.
        end
        // If Enable=0, the entire block is bypassed, retaining Q's previous value.
    end

endmodule