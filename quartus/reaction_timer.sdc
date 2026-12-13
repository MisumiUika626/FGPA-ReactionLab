create_clock -name clk -period 20.000 [get_ports clk]
derive_clock_uncertainty
# 外部按键和开关只进入同步链，显示及音频无外部采样时钟。
set_false_path -from [get_ports {key_* sw_*}]
set_false_path -to [all_outputs]
