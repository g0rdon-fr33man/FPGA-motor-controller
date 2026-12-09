// UART приемник 8N1
module uart_rx #(
    parameter CLK_HZ = 50_000_000,
    parameter BAUD   = 115200
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx,
    output reg  [7:0] data,
    output reg        valid      // импульс на 1 такт, когда принят байт
);
    localparam CPB  = CLK_HZ / BAUD;   // тактов на бит
    localparam HALF = CPB / 2;

    localparam S_IDLE = 2'd0, S_START = 2'd1, S_DATA = 2'd2, S_STOP = 2'd3;

    // синхронизатор асинхронного входа
    reg [1:0] rx_sync;
    always @(posedge clk) rx_sync <= {rx_sync[0], rx};
    wire rxs = rx_sync[1];

    reg [1:0]  st;
    reg [15:0] cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  sh;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= S_IDLE; cnt <= 0; bit_idx <= 0; sh <= 0;
            data <= 0; valid <= 1'b0;
        end else begin
            valid <= 1'b0;
            case (st)
                S_IDLE: begin
                    cnt <= 0;
                    if (!rxs) st <= S_START;
                end
                // ждем середину стартового бита
                S_START: begin
                    if (cnt == HALF - 1) begin
                        cnt <= 0;
                        if (!rxs) begin st <= S_DATA; bit_idx <= 0; end
                        else st <= S_IDLE;           // ложный старт
                    end else cnt <= cnt + 1'b1;
                end
                // читаем биты в середине каждого (LSB первым)
                S_DATA: begin
                    if (cnt == CPB - 1) begin
                        cnt <= 0;
                        sh  <= {rxs, sh[7:1]};
                        if (bit_idx == 3'd7) st <= S_STOP;
                        else bit_idx <= bit_idx + 1'b1;
                    end else cnt <= cnt + 1'b1;
                end
                // середина стоп-бита
                S_STOP: begin
                    if (cnt == CPB - 1) begin
                        st <= S_IDLE;
                        if (rxs) begin data <= sh; valid <= 1'b1; end
                    end else cnt <= cnt + 1'b1;
                end
            endcase
        end
    end
endmodule
