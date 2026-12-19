# Design Project Part 2 – SPI Sensor SoC Integration

## Overview

In this project, I integrated the SPI master from Part 1 into a custom AXI4-Lite peripheral on the Zybo Z7. The goal was to communicate with the PMOD ALS ambient light sensor using the Zynq Processing System and display the measured light levels through a serial terminal using a C program developed in Vitis.

## Design Summary

I began by packaging the SPI master from Part 1 into a custom AXI4-Lite IP called spi_controller. I created memory-mapped registers to control the SPI transfers, adjust the clock divider, and read the incoming sensor data.

I then connected the custom IP to the Zynq Processing System through the AXI Interconnect and configured the system clock to 50 MHz. I added the pin constraints for the PMOD ALS sensor, generated the bitstream, and exported the hardware platform to Vitis.

### Vivado Block Diagram
<img width="1068" height="456" alt="image" src="https://github.com/user-attachments/assets/f6381f29-6359-4579-98be-12b5e3c8907e" />


## Verification and Results

I created an AXI4-Lite testbench to test the register read and write operations, SPI transfer sequence, and software reset functionality. The testbench used a known MISO data pattern to check whether the SPI controller received the expected 16-bit data.

In Vitis, I developed a C program with a serial menu that allowed the user to enable and disable the SPI controller, perform individual sensor readings, display register values, adjust the clock divider, and reset the controller. I also implemented a function to collect 16 consecutive light readings and calculate the minimum, average, and maximum values.

### Waveforms 
Same as SPI 1. 

### PuTTY Terminal Output
<img width="1916" height="1138" alt="Screenshot 2026-12-17 201044" src="https://github.com/user-attachments/assets/ea22abb0-df12-4f08-9a42-559214f3ba71" />

## Outcomes and Problems

Although I completed the hardware design and software implementation, I was unable to obtain the expected final output in PuTTY. When running the application, the serial terminal displayed garbled characters and unreadable symbols instead of the expected menu and sensor readings.

I believe this issue may have been caused by a clock configuration problem or a mismatch between the UART baud rate and the baud rate configured in PuTTY. If the timing between the transmitted and received serial data was out of sync, the terminal could have incorrectly interpreted the incoming bits, resulting in the corrupted characters shown above.

Due to this issue, I was unable to fully verify the communication with the PMOD ALS sensor or confirm the accuracy of the light readings. Further troubleshooting of the UART configuration, clock settings, and SPI connections would be needed to determine the exact cause of the failure.

## References

- Lab Manual
- ChatGPT
