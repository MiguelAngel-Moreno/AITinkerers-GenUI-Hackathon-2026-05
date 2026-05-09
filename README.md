## AI Tinkerers - Generative UI Hackaton

_________________________________________________

# My A-HMI
_________________________________________________


Source code of the project developed during the "Generative UI Hackaton" on May 9, 2026.

<br>

The directory structure of the repository is as follows:
```
Root
  ├── G-BESS
  └── A-HMI
```
Where:

- G-BESS :  Holds the project and source code of the "Grumpy-BESS" simulator application.
- A-HMI :  Holds the project and source code of the "A-HMI" generative UI agent application.

<br>

a) The "Grumpy-BESS" project is a native application that requires the Lazarus/FPC IDE 4.0 to compile/build, it is self-contained, no other dependencies are required.  The idea is to be able to run the "G-BESS" simulator in a Raspberry-Pi single-board computer (SBC), which Lazarus/FPC supports.

b) The "My A-HMI" project is a native application that requires the Delphi IDE 13.0 and the "MakerAI" component suite to compile/build, no other dependencies are required.  The idea is to be able to run the "My A-HMI" agent in Windows, macOS, Linux, iOS (iPhone) and Android, which Delphi supports.


## Application Images

![A-HMI showing AC input power](AI Tinkerers - Generative UI Hackaton - My A-HMI - 001.png)

![A-HMI showing battery capacity](AI Tinkerers - Generative UI Hackaton - My A-HMI - 002.png)

![A-HMI showing AC output power](AI Tinkerers - Generative UI Hackaton - My A-HMI - 003.png)

![A-HMI showing battery SOC](AI Tinkerers - Generative UI Hackaton - My A-HMI - 004.png)

<br>

## How to run the project

1. In the A-HMI application main form source code, update the IP address of the G-BESS simulator as follows:
- If running in the same computer, set it to '127.0.0.1'
- If running in separate computers, set it to the IP of the other computer
2. Compile the two projects: the G-BESS and the A-HMI applications.
3. Execute the G-BESS application and "turn on" the battery charger and discharger, the operational parameters will update continuously.
4. Execute the A-HMI agent.
5. Issue a request in the A-HMI agent asking for any of the values of the G-BESS simulator by its name.
6. The agent will resolve how get the Modbus address of the requested value and issue a Modbus "read register" command to the G-BESS simulator application.
7. The value will be sent back to the A-HMI agent application in a Modbus response message.
8. The A-HMI agent will process the response and it will dynamically generate the display of the value following these simple formatting rules:
- Input related values: blue text
- Battery related values: orange text
- Output related values: green text
- Remaining capacity and State-Of-Charge (SOC) will additionaly generate a progess bar

<br>

### Contact information

You can contact me through any of my channels:

- LinkedIn: <br> [Miguel Angel Moreno](https://www.linkedin.com/in/miguel-angel-moreno-r/)
    
- X / Twitter: <br> [@mgl_moreno](https://twitter.com/mgl_moreno)
    
<br>

Have fun with the code !!

**Miguel**
