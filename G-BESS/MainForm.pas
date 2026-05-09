unit MainForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Sockets, BaseUnix,
  Forms, Controls, Graphics, Dialogs, ExtCtrls, StdCtrls, ComCtrls;

const
  SamplePeriodSeconds = 1;
  SamplePeriodHours = SamplePeriodSeconds / 3600.0;
  ModbusPort = 1502;

type
  TMetricId = (
    midAcvIn,
    midAciIn,
    midAcpIn,
    midAcapIn,
    midAcpfIn,
    midDcvBatt,
    midDciBattCharge,
    midDcpBattCharge,
    midDciBattDischarge,
    midDcpBattDischarge,
    midCapBattTotal,
    midEffBatt,
    midCapBattRemain,
    midSocBatt,
    midAcvOut,
    midAciOut,
    midAcpOut,
    midAcapOut,
    midAcpfOut
  );

  TMetricInfo = record
    Code: string;
    Title: string;
    UnitText: string;
    Address: Word;
    Scale: Integer;
  end;

  TGBessState = record
    Values: array[TMetricId] of Double;
    ChargerOn: Boolean;
    DischargerOn: Boolean;
    UpTimeSeconds: QWord;
  end;

  TRegisterReadEvent = function(Address: Word; out Value: Word): Boolean of object;
  TStatusEvent = procedure(const MessageText: string) of object;

  TModbusServerThread = class(TThread)
  private
    FListenSocket: LongInt;
    FOnReadRegister: TRegisterReadEvent;
    FOnStatus: TStatusEvent;
    FStatusMessage: string;
    procedure DoStatus;
    procedure SendStatus(const MessageText: string);
    function ReadExact(SocketHandle: LongInt; var Buffer; Count: SizeInt): Boolean;
    procedure HandleClient(SocketHandle: LongInt);
  protected
    procedure Execute; override;
  public
    constructor Create(AOnReadRegister: TRegisterReadEvent; AOnStatus: TStatusEvent);
    destructor Destroy; override;
    procedure StopServer;
  end;

  TMainForm = class(TForm)
  private
    FState: TGBessState;
    FStateLock: TRTLCriticalSection;
    FTimer: TTimer;
    FStatusBar: TStatusBar;
    FSocLabel: TLabel;
    FUpTimeLabel: TLabel;
    FChargerButton: TButton;
    FDischargerButton: TButton;
    FEdits: array[TMetricId] of TEdit;
    FModbusServer: TModbusServerThread;
    procedure BuildInterface;
    procedure AddMetricRow(AParent: TWinControl; Metric: TMetricId; Row: Integer);
    procedure InitializeState;
    procedure TimerTick(Sender: TObject);
    procedure ChargerButtonClick(Sender: TObject);
    procedure DischargerButtonClick(Sender: TObject);
    procedure ChargeUpClick(Sender: TObject);
    procedure ChargeDownClick(Sender: TObject);
    procedure DischargeUpClick(Sender: TObject);
    procedure DischargeDownClick(Sender: TObject);
    procedure UpdateCalculatedValues;
    procedure RefreshDisplay;
    procedure SetStatus(const MessageText: string);
    function FormatUpTime(Seconds: QWord): string;
    function ReadRegister(Address: Word; out Value: Word): Boolean;
  public
    constructor Create(TheOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  MainFormInstance: TMainForm;

implementation

const
  MetricInfo: array[TMetricId] of TMetricInfo = (
    (Code: 'acv_in'; Title: 'AC Voltage Input'; UnitText: 'V'; Address: $5001; Scale: 10),
    (Code: 'aci_in'; Title: 'AC Current Input'; UnitText: 'A'; Address: $5002; Scale: 10),
    (Code: 'acp_in'; Title: 'AC Power Input'; UnitText: 'W'; Address: $5003; Scale: 10),
    (Code: 'acap_in'; Title: 'AC Apparent Power Input'; UnitText: 'VA'; Address: $5004; Scale: 10),
    (Code: 'acpf_in'; Title: 'AC Power Factor Input'; UnitText: '%'; Address: $5005; Scale: 100),
    (Code: 'dcv_batt'; Title: 'Battery Voltage'; UnitText: 'V'; Address: $5011; Scale: 10),
    (Code: 'dci_batt_charge'; Title: 'Battery Charging Current'; UnitText: 'A'; Address: $5012; Scale: 10),
    (Code: 'dcp_batt_charge'; Title: 'Battery Charging Power'; UnitText: 'W'; Address: $5013; Scale: 10),
    (Code: 'dci_batt_discharge'; Title: 'Battery Discharging Current'; UnitText: 'A'; Address: $5014; Scale: 10),
    (Code: 'dcp_batt_discharge'; Title: 'Battery Discharging Power'; UnitText: 'W'; Address: $5015; Scale: 10),
    (Code: 'cap_batt_total'; Title: 'Battery Capacity Total'; UnitText: 'Ah'; Address: $5016; Scale: 10),
    (Code: 'eff_batt'; Title: 'Battery Efficiency'; UnitText: '%'; Address: $5017; Scale: 100),
    (Code: 'cap_batt_remain'; Title: 'Battery Capacity Remaining'; UnitText: 'Ah'; Address: $5018; Scale: 10),
    (Code: 'soc_batt'; Title: 'Battery State of Charge'; UnitText: '%'; Address: $5019; Scale: 100),
    (Code: 'acv_out'; Title: 'AC Voltage Output'; UnitText: 'V'; Address: $5021; Scale: 10),
    (Code: 'aci_out'; Title: 'AC Current Output'; UnitText: 'A'; Address: $5022; Scale: 10),
    (Code: 'acp_out'; Title: 'AC Power Output'; UnitText: 'W'; Address: $5023; Scale: 10),
    (Code: 'acap_out'; Title: 'AC Apparent Power Output'; UnitText: 'VA'; Address: $5024; Scale: 10),
    (Code: 'acpf_out'; Title: 'AC Power Factor Output'; UnitText: '%'; Address: $5025; Scale: 100)
  );

function HostToNetworkWord(Value: Word): Word;
begin
  Result := ((Value and $00FF) shl 8) or ((Value and $FF00) shr 8);
end;

function NetworkToHostWord(Value: Word): Word;
begin
  Result := HostToNetworkWord(Value);
end;

procedure WriteWordBE(var Buffer: array of Byte; Offset: Integer; Value: Word);
begin
  Buffer[Offset] := (Value shr 8) and $FF;
  Buffer[Offset + 1] := Value and $FF;
end;

function ReadWordBE(const Buffer: array of Byte; Offset: Integer): Word;
begin
  Result := (Word(Buffer[Offset]) shl 8) or Buffer[Offset + 1];
end;

constructor TModbusServerThread.Create(AOnReadRegister: TRegisterReadEvent;
  AOnStatus: TStatusEvent);
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FListenSocket := -1;
  FOnReadRegister := AOnReadRegister;
  FOnStatus := AOnStatus;
end;

destructor TModbusServerThread.Destroy;
begin
  StopServer;
  inherited Destroy;
end;

procedure TModbusServerThread.StopServer;
begin
  Terminate;
  if FListenSocket >= 0 then
  begin
    fpShutdown(FListenSocket, 2);
    fpClose(FListenSocket);
    FListenSocket := -1;
  end;
end;

procedure TModbusServerThread.DoStatus;
begin
  if Assigned(FOnStatus) then
    FOnStatus(FStatusMessage);
end;

procedure TModbusServerThread.SendStatus(const MessageText: string);
begin
  if Assigned(FOnStatus) then
  begin
    FStatusMessage := MessageText;
    Synchronize(@DoStatus);
  end;
end;

function TModbusServerThread.ReadExact(SocketHandle: LongInt; var Buffer;
  Count: SizeInt): Boolean;
var
  DoneBytes: SizeInt;
  ReadBytes: ssize_t;
  BufferPtr: PByte;
begin
  Result := False;
  DoneBytes := 0;
  BufferPtr := @Buffer;
  while (DoneBytes < Count) and (not Terminated) do
  begin
    ReadBytes := fpRecv(SocketHandle, Pointer(BufferPtr + DoneBytes),
      Count - DoneBytes, 0);
    if ReadBytes <= 0 then
      Exit;
    Inc(DoneBytes, ReadBytes);
  end;
  Result := DoneBytes = Count;
end;

procedure TModbusServerThread.HandleClient(SocketHandle: LongInt);
var
  Header: array[0..6] of Byte;
  Payload: array of Byte;
  Response: array[0..11] of Byte;
  ExceptionResponse: array[0..8] of Byte;
  TransactionId: Word;
  ProtocolId: Word;
  LengthField: Word;
  UnitId: Byte;
  FunctionCode: Byte;
  Address: Word;
  Quantity: Word;
  RegisterValue: Word;
begin
  while (not Terminated) and ReadExact(SocketHandle, Header, SizeOf(Header)) do
  begin
    TransactionId := ReadWordBE(Header, 0);
    ProtocolId := ReadWordBE(Header, 2);
    LengthField := ReadWordBE(Header, 4);
    UnitId := Header[6];
    if (ProtocolId <> 0) or (LengthField = 0) or (LengthField > 253) then
      Break;

    SetLength(Payload, LengthField - 1);
    if (Length(Payload) = 0) or
      (not ReadExact(SocketHandle, Payload[0], Length(Payload))) then
      Break;

    FunctionCode := Payload[0];
    if (FunctionCode = $03) and (Length(Payload) >= 5) then
    begin
      Address := ReadWordBE(Payload, 1);
      Quantity := ReadWordBE(Payload, 3);
      if (Quantity = 1) and Assigned(FOnReadRegister) and
        FOnReadRegister(Address, RegisterValue) then
      begin
        FillByte(Response, SizeOf(Response), 0);
        WriteWordBE(Response, 0, TransactionId);
        WriteWordBE(Response, 2, 0);
        WriteWordBE(Response, 4, 5);
        Response[6] := UnitId;
        Response[7] := $03;
        Response[8] := 2;
        WriteWordBE(Response, 9, RegisterValue);
        fpSend(SocketHandle, @Response[0], 11, 0);
      end
      else
      begin
        FillByte(ExceptionResponse, SizeOf(ExceptionResponse), 0);
        WriteWordBE(ExceptionResponse, 0, TransactionId);
        WriteWordBE(ExceptionResponse, 2, 0);
        WriteWordBE(ExceptionResponse, 4, 3);
        ExceptionResponse[6] := UnitId;
        ExceptionResponse[7] := FunctionCode or $80;
        ExceptionResponse[8] := $02;
        fpSend(SocketHandle, @ExceptionResponse[0], 9, 0);
      end;
    end
    else
    begin
      FillByte(ExceptionResponse, SizeOf(ExceptionResponse), 0);
      WriteWordBE(ExceptionResponse, 0, TransactionId);
      WriteWordBE(ExceptionResponse, 2, 0);
      WriteWordBE(ExceptionResponse, 4, 3);
      ExceptionResponse[6] := UnitId;
      ExceptionResponse[7] := FunctionCode or $80;
      ExceptionResponse[8] := $01;
      fpSend(SocketHandle, @ExceptionResponse[0], 9, 0);
    end;
  end;
end;

procedure TModbusServerThread.Execute;
var
  Addr: TInetSockAddr;
  ClientSocket: LongInt;
  One: LongInt;
begin
  FListenSocket := fpSocket(AF_INET, SOCK_STREAM, 0);
  if FListenSocket < 0 then
  begin
    SendStatus('Modbus TCP socket creation failed');
    Exit;
  end;

  One := 1;
  fpSetSockOpt(FListenSocket, SOL_SOCKET, SO_REUSEADDR, @One, SizeOf(One));

  FillByte(Addr, SizeOf(Addr), 0);
  Addr.sin_family := AF_INET;
  Addr.sin_port := HostToNetworkWord(ModbusPort);
  Addr.sin_addr.s_addr := 0;

  if fpBind(FListenSocket, @Addr, SizeOf(Addr)) <> 0 then
  begin
    SendStatus('Modbus TCP bind failed on port ' + IntToStr(ModbusPort));
    Exit;
  end;

  if fpListen(FListenSocket, 5) <> 0 then
  begin
    SendStatus('Modbus TCP listen failed');
    Exit;
  end;

  SendStatus('Modbus TCP listening on port ' + IntToStr(ModbusPort));
  while not Terminated do
  begin
    ClientSocket := fpAccept(FListenSocket, nil, nil);
    if ClientSocket >= 0 then
    begin
      try
        HandleClient(ClientSocket);
      finally
        fpClose(ClientSocket);
      end;
    end;
  end;
end;

constructor TMainForm.Create(TheOwner: TComponent);
begin
  inherited Create(TheOwner);
  InitCriticalSection(FStateLock);
  InitializeState;
  BuildInterface;
  RefreshDisplay;

  FTimer := TTimer.Create(Self);
  FTimer.Interval := SamplePeriodSeconds * 1000;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;

  FModbusServer := TModbusServerThread.Create(@ReadRegister, @SetStatus);
end;

destructor TMainForm.Destroy;
begin
  if Assigned(FModbusServer) then
  begin
    FModbusServer.StopServer;
    FModbusServer.WaitFor;
    FreeAndNil(FModbusServer);
  end;
  DoneCriticalSection(FStateLock);
  inherited Destroy;
end;

procedure TMainForm.InitializeState;
begin
  FillByte(FState, SizeOf(FState), 0);
  FState.Values[midAcvIn] := 230.0;
  FState.Values[midDcvBatt] := 800.0;
  FState.Values[midCapBattTotal] := 100.0;
  FState.Values[midEffBatt] := 95.0;
  FState.Values[midCapBattRemain] := 50.0;
  FState.Values[midAcvOut] := 230.0;
  FState.Values[midAcpfOut] := 95.0;
  FState.ChargerOn := False;
  FState.DischargerOn := False;
  UpdateCalculatedValues;
end;

procedure TMainForm.BuildInterface;
var
  TopPanel: TPanel;
  MiddlePanel: TPanel;
  LeftPanel: TPanel;
  WorkPanel: TPanel;
  TitleLabel: TLabel;
  Pages: TPageControl;
  InputTab: TTabSheet;
  BatteryTab: TTabSheet;
  OutputTab: TTabSheet;
  Button: TButton;
begin
  Caption := 'G-BESS';
  Width := 980;
  Height := 640;
  Position := poScreenCenter;

  TopPanel := TPanel.Create(Self);
  TopPanel.Parent := Self;
  TopPanel.Align := alTop;
  TopPanel.Height := 56;
  TopPanel.BevelOuter := bvNone;
  TopPanel.Color := $00202020;

  TitleLabel := TLabel.Create(Self);
  TitleLabel.Parent := TopPanel;
  TitleLabel.Caption := 'G-BESS Energy Storage Simulator';
  TitleLabel.Font.Color := clWhite;
  TitleLabel.Font.Size := 18;
  TitleLabel.Font.Style := [fsBold];
  TitleLabel.Left := 18;
  TitleLabel.Top := 15;

  FStatusBar := TStatusBar.Create(Self);
  FStatusBar.Parent := Self;
  FStatusBar.Align := alBottom;
  FStatusBar.SimplePanel := True;
  FStatusBar.SimpleText := 'Starting';

  MiddlePanel := TPanel.Create(Self);
  MiddlePanel.Parent := Self;
  MiddlePanel.Align := alClient;
  MiddlePanel.BevelOuter := bvNone;

  LeftPanel := TPanel.Create(Self);
  LeftPanel.Parent := MiddlePanel;
  LeftPanel.Align := alLeft;
  LeftPanel.Width := 240;
  LeftPanel.BevelOuter := bvNone;
  LeftPanel.BorderSpacing.Around := 12;

  FChargerButton := TButton.Create(Self);
  FChargerButton.Parent := LeftPanel;
  FChargerButton.Caption := 'Turn Charger On';
  FChargerButton.SetBounds(0, 12, 200, 34);
  FChargerButton.OnClick := @ChargerButtonClick;

  Button := TButton.Create(Self);
  Button.Parent := LeftPanel;
  Button.Caption := 'Charge +0.1 A';
  Button.SetBounds(0, 58, 96, 32);
  Button.OnClick := @ChargeUpClick;

  Button := TButton.Create(Self);
  Button.Parent := LeftPanel;
  Button.Caption := 'Charge -0.1 A';
  Button.SetBounds(104, 58, 96, 32);
  Button.OnClick := @ChargeDownClick;

  FDischargerButton := TButton.Create(Self);
  FDischargerButton.Parent := LeftPanel;
  FDischargerButton.Caption := 'Turn Discharger On';
  FDischargerButton.SetBounds(0, 112, 200, 34);
  FDischargerButton.OnClick := @DischargerButtonClick;

  Button := TButton.Create(Self);
  Button.Parent := LeftPanel;
  Button.Caption := 'Discharge +0.1 A';
  Button.SetBounds(0, 158, 96, 32);
  Button.OnClick := @DischargeUpClick;

  Button := TButton.Create(Self);
  Button.Parent := LeftPanel;
  Button.Caption := 'Discharge -0.1 A';
  Button.SetBounds(104, 158, 96, 32);
  Button.OnClick := @DischargeDownClick;

  FSocLabel := TLabel.Create(Self);
  FSocLabel.Parent := LeftPanel;
  FSocLabel.SetBounds(0, 218, 210, 24);
  FSocLabel.Font.Size := 14;
  FSocLabel.Font.Style := [fsBold];

  FUpTimeLabel := TLabel.Create(Self);
  FUpTimeLabel.Parent := LeftPanel;
  FUpTimeLabel.SetBounds(0, 252, 210, 24);
  FUpTimeLabel.Font.Size := 12;

  WorkPanel := TPanel.Create(Self);
  WorkPanel.Parent := MiddlePanel;
  WorkPanel.Align := alClient;
  WorkPanel.BevelOuter := bvNone;
  WorkPanel.BorderSpacing.Top := 12;
  WorkPanel.BorderSpacing.Right := 12;
  WorkPanel.BorderSpacing.Bottom := 12;

  Pages := TPageControl.Create(Self);
  Pages.Parent := WorkPanel;
  Pages.Align := alClient;

  InputTab := TTabSheet.Create(Self);
  InputTab.PageControl := Pages;
  InputTab.Caption := 'Input';
  AddMetricRow(InputTab, midAcvIn, 0);
  AddMetricRow(InputTab, midAciIn, 1);
  AddMetricRow(InputTab, midAcpIn, 2);
  AddMetricRow(InputTab, midAcapIn, 3);
  AddMetricRow(InputTab, midAcpfIn, 4);

  BatteryTab := TTabSheet.Create(Self);
  BatteryTab.PageControl := Pages;
  BatteryTab.Caption := 'Battery';
  AddMetricRow(BatteryTab, midDcvBatt, 0);
  AddMetricRow(BatteryTab, midDciBattCharge, 1);
  AddMetricRow(BatteryTab, midDcpBattCharge, 2);
  AddMetricRow(BatteryTab, midDciBattDischarge, 3);
  AddMetricRow(BatteryTab, midDcpBattDischarge, 4);
  AddMetricRow(BatteryTab, midCapBattTotal, 5);
  AddMetricRow(BatteryTab, midEffBatt, 6);
  AddMetricRow(BatteryTab, midCapBattRemain, 7);
  AddMetricRow(BatteryTab, midSocBatt, 8);

  OutputTab := TTabSheet.Create(Self);
  OutputTab.PageControl := Pages;
  OutputTab.Caption := 'Output';
  AddMetricRow(OutputTab, midAcvOut, 0);
  AddMetricRow(OutputTab, midAciOut, 1);
  AddMetricRow(OutputTab, midAcpOut, 2);
  AddMetricRow(OutputTab, midAcapOut, 3);
  AddMetricRow(OutputTab, midAcpfOut, 4);
end;

procedure TMainForm.AddMetricRow(AParent: TWinControl; Metric: TMetricId; Row: Integer);
var
  TopPos: Integer;
  AddressLabel: TLabel;
  NameLabel: TLabel;
  UnitLabel: TLabel;
begin
  TopPos := 20 + Row * 44;

  AddressLabel := TLabel.Create(Self);
  AddressLabel.Parent := AParent;
  AddressLabel.Caption := '0x' + IntToHex(MetricInfo[Metric].Address, 4);
  AddressLabel.SetBounds(20, TopPos + 8, 72, 22);
  AddressLabel.Font.Style := [fsBold];

  NameLabel := TLabel.Create(Self);
  NameLabel.Parent := AParent;
  NameLabel.Caption := MetricInfo[Metric].Code + ' - ' + MetricInfo[Metric].Title;
  NameLabel.SetBounds(108, TopPos + 8, 310, 22);

  FEdits[Metric] := TEdit.Create(Self);
  FEdits[Metric].Parent := AParent;
  FEdits[Metric].ReadOnly := True;
  FEdits[Metric].Alignment := taRightJustify;
  FEdits[Metric].SetBounds(430, TopPos, 130, 30);

  UnitLabel := TLabel.Create(Self);
  UnitLabel.Parent := AParent;
  UnitLabel.Caption := MetricInfo[Metric].UnitText;
  UnitLabel.SetBounds(574, TopPos + 8, 60, 22);
end;

procedure TMainForm.UpdateCalculatedValues;
var
  ChargeCurrent: Double;
  DischargeCurrent: Double;
begin
  if FState.ChargerOn then
    ChargeCurrent := FState.Values[midDciBattCharge]
  else
    ChargeCurrent := 0.0;

  if FState.DischargerOn then
    DischargeCurrent := FState.Values[midDciBattDischarge]
  else
    DischargeCurrent := 0.0;

  FState.Values[midCapBattRemain] := EnsureRange(
    FState.Values[midCapBattRemain] +
    ((ChargeCurrent - DischargeCurrent) * SamplePeriodHours),
    0.0,
    FState.Values[midCapBattTotal]);

  if FState.Values[midCapBattTotal] > 0 then
    FState.Values[midSocBatt] :=
      EnsureRange(100.0 * FState.Values[midCapBattRemain] /
      FState.Values[midCapBattTotal], 0.0, 100.0)
  else
    FState.Values[midSocBatt] := 0.0;

  FState.Values[midDcpBattCharge] :=
    FState.Values[midDcvBatt] * ChargeCurrent;
  FState.Values[midDcpBattDischarge] :=
    FState.Values[midDcvBatt] * DischargeCurrent;

  FState.Values[midAcpIn] := FState.Values[midDcpBattCharge];
  FState.Values[midAcapIn] := FState.Values[midAcpIn];
  if FState.Values[midAcvIn] > 0 then
    FState.Values[midAciIn] := FState.Values[midAcapIn] / FState.Values[midAcvIn]
  else
    FState.Values[midAciIn] := 0.0;
  if FState.Values[midAcapIn] > 0 then
    FState.Values[midAcpfIn] := 100.0 * FState.Values[midAcpIn] /
      FState.Values[midAcapIn]
  else
    FState.Values[midAcpfIn] := 0.0;

  FState.Values[midAcpOut] := FState.Values[midDcpBattDischarge];
  if FState.Values[midAcpfOut] > 0 then
    FState.Values[midAcapOut] := FState.Values[midAcpOut] /
      (FState.Values[midAcpfOut] / 100.0)
  else
    FState.Values[midAcapOut] := 0.0;
  if FState.Values[midAcvOut] > 0 then
    FState.Values[midAciOut] := FState.Values[midAcapOut] / FState.Values[midAcvOut]
  else
    FState.Values[midAciOut] := 0.0;
end;

procedure TMainForm.TimerTick(Sender: TObject);
begin
  EnterCriticalSection(FStateLock);
  try
    Inc(FState.UpTimeSeconds, SamplePeriodSeconds);
    UpdateCalculatedValues;
  finally
    LeaveCriticalSection(FStateLock);
  end;
  RefreshDisplay;
end;

procedure TMainForm.ChargerButtonClick(Sender: TObject);
begin
  EnterCriticalSection(FStateLock);
  try
    FState.ChargerOn := not FState.ChargerOn;
    UpdateCalculatedValues;
  finally
    LeaveCriticalSection(FStateLock);
  end;
  RefreshDisplay;
end;

procedure TMainForm.DischargerButtonClick(Sender: TObject);
begin
  EnterCriticalSection(FStateLock);
  try
    FState.DischargerOn := not FState.DischargerOn;
    UpdateCalculatedValues;
  finally
    LeaveCriticalSection(FStateLock);
  end;
  RefreshDisplay;
end;

procedure TMainForm.ChargeUpClick(Sender: TObject);
begin
  EnterCriticalSection(FStateLock);
  try
    FState.Values[midDciBattCharge] :=
      RoundTo(FState.Values[midDciBattCharge] + 0.1, -1);
    UpdateCalculatedValues;
  finally
    LeaveCriticalSection(FStateLock);
  end;
  RefreshDisplay;
end;

procedure TMainForm.ChargeDownClick(Sender: TObject);
begin
  EnterCriticalSection(FStateLock);
  try
    FState.Values[midDciBattCharge] :=
      Max(0.0, RoundTo(FState.Values[midDciBattCharge] - 0.1, -1));
    UpdateCalculatedValues;
  finally
    LeaveCriticalSection(FStateLock);
  end;
  RefreshDisplay;
end;

procedure TMainForm.DischargeUpClick(Sender: TObject);
begin
  EnterCriticalSection(FStateLock);
  try
    FState.Values[midDciBattDischarge] :=
      RoundTo(FState.Values[midDciBattDischarge] + 0.1, -1);
    UpdateCalculatedValues;
  finally
    LeaveCriticalSection(FStateLock);
  end;
  RefreshDisplay;
end;

procedure TMainForm.DischargeDownClick(Sender: TObject);
begin
  EnterCriticalSection(FStateLock);
  try
    FState.Values[midDciBattDischarge] :=
      Max(0.0, RoundTo(FState.Values[midDciBattDischarge] - 0.1, -1));
    UpdateCalculatedValues;
  finally
    LeaveCriticalSection(FStateLock);
  end;
  RefreshDisplay;
end;

function TMainForm.FormatUpTime(Seconds: QWord): string;
var
  Hours: QWord;
  Minutes: QWord;
  RemainingSeconds: QWord;
begin
  Hours := Seconds div 3600;
  Minutes := (Seconds mod 3600) div 60;
  RemainingSeconds := Seconds mod 60;
  Result := Format('%.2d:%.2d:%.2d', [Hours, Minutes, RemainingSeconds]);
end;

procedure TMainForm.RefreshDisplay;
var
  Snapshot: TGBessState;
  Metric: TMetricId;
begin
  EnterCriticalSection(FStateLock);
  try
    Snapshot := FState;
  finally
    LeaveCriticalSection(FStateLock);
  end;

  for Metric := Low(TMetricId) to High(TMetricId) do
    if Assigned(FEdits[Metric]) then
      FEdits[Metric].Text := FormatFloat('0.0##', Snapshot.Values[Metric]);

  if Snapshot.ChargerOn then
    FChargerButton.Caption := 'Turn Charger Off'
  else
    FChargerButton.Caption := 'Turn Charger On';

  if Snapshot.DischargerOn then
    FDischargerButton.Caption := 'Turn Discharger Off'
  else
    FDischargerButton.Caption := 'Turn Discharger On';

  FSocLabel.Caption := Format('SOC: %.2f%%', [Snapshot.Values[midSocBatt]]);
  FUpTimeLabel.Caption := 'Up time: ' + FormatUpTime(Snapshot.UpTimeSeconds);
end;

procedure TMainForm.SetStatus(const MessageText: string);
begin
  if Assigned(FStatusBar) then
    FStatusBar.SimpleText := MessageText;
end;

function TMainForm.ReadRegister(Address: Word; out Value: Word): Boolean;
var
  Metric: TMetricId;
  ScaledValue: Integer;
begin
  Result := False;
  Value := 0;

  EnterCriticalSection(FStateLock);
  try
    for Metric := Low(TMetricId) to High(TMetricId) do
      if MetricInfo[Metric].Address = Address then
      begin
        ScaledValue := Round(FState.Values[Metric] * MetricInfo[Metric].Scale);
        ScaledValue := EnsureRange(ScaledValue, 0, High(Word));
        Value := Word(ScaledValue);
        Exit(True);
      end;
  finally
    LeaveCriticalSection(FStateLock);
  end;
end;

end.
