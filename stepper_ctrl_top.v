// Верхний уровень: UART -> разбор команды -> N каналов шаговых двигателей
module stepper_ctrl_top #(
    parameter CLK_HZ        = 50_000_000,
    parameter BAUD          = 115200,
    parameter N_MOTORS      = 3,
    parameter EN_ACTIVE_LOW = 1          
)(
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 uart_rx_pin,

    output wire [N_MOTORS-1:0]  step_pin,
    output wire [N_MOTORS-1:0]  dir_pin,
    output wire [N_MOTORS-1:0]  en_pin
);
    wire [7:0]  rx_data;
    wire        rx_valid;

    uart_rx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) u_rx (
        .clk(clk), .rst_n(rst_n), .rx(uart_rx_pin),
        .data(rx_data), .valid(rx_valid)
    );

    wire        cmd_valid, cmd_en, cmd_dir;
    wire [7:0]  cmd_motor;
    wire [15:0] cmd_freq;
    wire [31:0] cmd_count;

    cmd_parser #(.CLK_HZ(CLK_HZ)) u_parser (
        .clk(clk), .rst_n(rst_n),
        .rx_data(rx_data), .rx_valid(rx_valid),
        .cmd_valid(cmd_valid), .cmd_motor(cmd_motor),
        .cmd_en(cmd_en), .cmd_dir(cmd_dir),
        .cmd_freq(cmd_freq), .cmd_count(cmd_count)
    );

    genvar i;
    generate
        for (i = 0; i < N_MOTORS; i = i + 1) begin : g_motor
            wire drv_en;
            stepper_channel #(.CLK_HZ(CLK_HZ)) u_ch (
                .clk(clk), .rst_n(rst_n),
                .load   (cmd_valid && (cmd_motor == i)),
                .en_in  (cmd_en),
                .dir_in (cmd_dir),
                .freq_in(cmd_freq),
                .count_in(cmd_count),
                .step(step_pin[i]),
                .dir (dir_pin[i]),
                .drv_en(drv_en),
                .busy()
            );
            assign en_pin[i] = EN_ACTIVE_LOW ? ~drv_en : drv_en;
        end
    endgenerate
endmodule
