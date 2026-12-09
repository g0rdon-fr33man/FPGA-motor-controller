// Разбор текстовой команды из потока ASCII-символов UART.

//     <двигатель> <вкл> <направление> <частота_Гц> <кол-во_импульсов><Enter>
//
// Пример:  "1 1 0 1000 10000\n"

module cmd_parser #(
    parameter CLK_HZ     = 50_000_000,
    parameter TIMEOUT_MS = 2000          // сброс разбора, если строка не закончена
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire [7:0]  rx_data,
    input  wire        rx_valid,

    output reg         cmd_valid,        // импульс 1 такт: команда принята
    output reg  [7:0]  cmd_motor,
    output reg         cmd_en,
    output reg         cmd_dir,
    output reg  [15:0] cmd_freq,
    output reg  [31:0] cmd_count
);
    localparam TMO_CLKS = (CLK_HZ / 1000) * TIMEOUT_MS;

    reg [2:0]  field_idx;   // номер текущего поля: 0..4, 5 = все поля уже приняты
    reg [39:0] acc;         // накапливаемое число
    reg        have_digit;  // в текущем поле уже есть цифры
    reg        err;         // в строке обнаружена ошибка
    reg [31:0] tmo;

    wire is_digit = (rx_data >= "0") && (rx_data <= "9");
    wire is_sep   = (rx_data == " ") || (rx_data == 8'h09) || (rx_data == ",");
    wire is_eol   = (rx_data == 8'h0D) || (rx_data == 8'h0A);

    wire [39:0] acc_next = acc * 40'd10 + {36'd0, rx_data[3:0]};
    wire        acc_ovf  = (acc_next > 40'h00_FFFF_FFFF);

    // значение текущего поля выходит за допустимый диапазон
    reg field_bad;
    always @* begin
        case (field_idx)
            3'd0:    field_bad = (acc > 40'd255);
            3'd1:    field_bad = (acc > 40'd1);
            3'd2:    field_bad = (acc > 40'd1);
            3'd3:    field_bad = (acc > 40'd65535);
            3'd4:    field_bad = 1'b0;            
            default: field_bad = 1'b1;            
        endcase
    end

    wire busy = (field_idx != 0) || have_digit || err;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            field_idx <= 0; acc <= 0; have_digit <= 0; err <= 0; tmo <= 0;
            cmd_valid <= 1'b0;
            cmd_motor <= 0; cmd_en <= 0; cmd_dir <= 0; cmd_freq <= 0; cmd_count <= 0;
        end else begin
            cmd_valid <= 1'b0;

            // таймаут незаконченной строки
            if (!busy || rx_valid) tmo <= 0;
            else if (tmo == TMO_CLKS) begin
                field_idx <= 0; acc <= 0; have_digit <= 0; err <= 0; tmo <= 0;
            end else tmo <= tmo + 1'b1;

            if (rx_valid) begin
                if (is_digit) begin
                    if (acc_ovf) err <= 1'b1;
                    else begin acc <= acc_next; have_digit <= 1'b1; end
                end

                else if (is_sep) begin
                    if (have_digit) begin
                        // закончилось число - сохраняем в нужное поле
                        if (field_bad || err) err <= 1'b1;
                        else begin
                            case (field_idx)
                                3'd0: cmd_motor <= acc[7:0];
                                3'd1: cmd_en    <= acc[0];
                                3'd2: cmd_dir   <= acc[0];
                                3'd3: cmd_freq  <= acc[15:0];
                                3'd4: cmd_count <= acc[31:0];
                                default: ;
                            endcase
                            field_idx <= field_idx + 1'b1;
                        end
                        acc <= 0; have_digit <= 1'b0;
                    end
                    
                end

                else if (is_eol) begin
                    if (have_digit) begin
                        // строка закончилась сразу после последнего числа
                        if (field_idx == 3'd4 && !err) begin
                            cmd_count <= acc[31:0];
                            cmd_valid <= 1'b1;
                        end
                    end else begin
                        // после последнего числа был пробел перед Enter
                        if (field_idx == 3'd5 && !err) cmd_valid <= 1'b1;
                    end
                    // готовимся к следующей строке (пустые строки и CRLF тоже сюда)
                    field_idx <= 0; acc <= 0; have_digit <= 0; err <= 0;
                end

                else err <= 1'b1;   // любой другой символ (буква, минус и т.д.)
            end
        end
    end
endmodule
