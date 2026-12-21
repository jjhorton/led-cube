cmake_minimum_required(VERSION 3.12)

include($ENV{PICO_SDK_PATH}/pico_sdk_init.cmake)

project(cube-patterns C CXX ASM)
set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)

pico_sdk_init()

add_executable(cube_patterns main.c effects.c)

pico_generate_pio_header(cube_patterns ${CMAKE_CURRENT_LIST_DIR}/ws2812.pio)

target_link_libraries(cube_patterns PRIVATE pico_stdlib pico_rand hardware_pio hardware_dma)

# Pattern names are printed over USB serial as each one starts (optional).
pico_enable_stdio_usb(cube_patterns 1)
pico_enable_stdio_uart(cube_patterns 0)

pico_add_extra_outputs(cube_patterns)
