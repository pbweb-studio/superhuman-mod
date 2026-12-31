# edgepad.asi

A small VISE plugin for players whose DualSense or DualSense Edge is not seen by `vise.input.pad_*`.
It reads the controller's HID reports (read only) and sends them to the scripts as the event
`edgepad:state`. `main.luau` uses the event when it is there and falls back to `vise.input` when not,
so nothing changes for anyone without the plugin.

Build with mingw-w64, with `vise.h` from the VISE SDK (`sdk/include/vise.h`) in this folder:

    x86_64-w64-mingw32-gcc -O2 -shared -static -I. -o edgepad.asi edgepad.c -lhid -lsetupapi

Put `edgepad.asi` in the `plugins` folder next to VISE's other plugins.

Parser test: `gcc -o parsertest test.c && ./parsertest`

Tried on LMB 0.9.1, VISE 1.2.1 and a DualSense Edge: flying with the controller worked there, where
without the plugin only the jump button did. Edge paddles and Fn buttons are not mapped.
The USB report path is covered by the parser test only.
