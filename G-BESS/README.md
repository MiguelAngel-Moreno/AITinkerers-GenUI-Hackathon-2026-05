# G-BESS

Lazarus/FPC GUI simulator for the Grumpy BESS energy storage system.

## Modbus TCP

The simulator listens on TCP port `1502` for Modbus TCP read holding register
requests, function code `0x03`. It supports single-register reads for the
addresses listed in `Docs/Grumpy BESS - Modbus specs.txt`.

Register scaling:

- Volt, current, power, and capacity values are multiplied by `10`.
- Power factor and SOC percentage values are multiplied by `100`.

Port `1502` is used instead of the privileged Modbus port `502` so the app can
run as a normal user during development.
