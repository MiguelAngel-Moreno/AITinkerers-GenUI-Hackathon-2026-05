# A-HMI

Generative UI agent with Delphi and MakerAI.

## MakerAI

The LLM chat and function are implemented with the MakerAI components

## Modbus TCP

You must set the IP address of the G-BESS simulator before compiling the application.

The tool capability to read values from the G-BESS simulator via Modbus is implemented natively in the application as a direct in-process function.

Another option is to provide the Modbus capability with a MCP Modbus server utility program.

## Generative UI

The values are displayed dynamically after each request based on simple formatting rules:
- Input related values: blue text
- Battery related values: orange text
- Output related values: green text
- Remaining capacity and State-Of-Charge (SOC) will additionaly generate a progess bar

