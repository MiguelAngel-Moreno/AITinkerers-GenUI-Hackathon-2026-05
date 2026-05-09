unit A_HMI_MainForm;

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, System.IOUtils,
  System.Variants, System.JSON, System.Threading, System.Net.HttpClient, System.Diagnostics, System.Math,
  FMX.Types, FMX.Controls, FMX.Forms, FMX.Graphics, FMX.Dialogs, FMX.Memo.Types, FMX.StdCtrls,
  FMX.Controls.Presentation, FMX.ScrollBox, FMX.Memo, FMX.Layouts, FMX.ListBox,
  IdTCPClient, IdGlobal,
  uMakerAi.Core,
  uMakerAi.ParamsRegistry,
  uMakerAi.Chat,
  uMakerAi.Chat.AiConnection,
  uMakerAi.Chat.Messages,
  uMakerAi.Tools.Functions,
  uMakerAi.Chat.OpenAi, FMX.TabControl;


const

  {------------------------------------------------------------------------------------------------}
  { Project constant definitions }

  SOpenAIModel      = 'gpt-5.4-mini';
  SGBessHost        = 'mbp24mgl-main.local';
  //SGBessHost        = '127.0.0.1';
  IGBessModbusPort  = 1502;


type

  TGBessRegisterInfo = record
    Code: string;
    Description: string;
    UnitText: string;
    Address: Word;
    ScaleDivisor: Double;
    Category: string;
    ShowProgress: Boolean;
  end;


type

  {------------------------------------------------------------------------------------------------}
  { TForm1 }

  TForm1 = class(TForm)
    Layout1: TLayout;
    Layout2: TLayout;
    Layout3: TLayout;
    MemoPrompt: TMemo;
    Layout4: TLayout;
    ButtonSend: TButton;
    MemoHistory: TMemo;
    OpenDialog1: TOpenDialog;
    ComboBoxDriver: TComboBox;
    LabelDriver: TLabel;
    ComboBoxModel: TComboBox;
    LabelModel: TLabel;
    ButtonAttach: TButton;
    AniIndicator1: TAniIndicator;
    AiOpenChat1: TAiOpenChat;
    TabControl1: TTabControl;
    TabItem1: TTabItem;
    TabItem2: TTabItem;
    AiFunctions1: TAiFunctions;
    LayoutUI: TLayout;

    procedure FormCreate( Sender: TObject );
    procedure FormDestroy( Sender: TObject );

    procedure ButtonAttachClick( Sender: TObject );
    procedure ButtonSendClick( Sender: TObject );
    procedure ComboBoxDriverChange( Sender: TObject );
    procedure ComboBoxModelChange( Sender: TObject );

    procedure AiConnReceiveData( const Sender: TObject; aMsg: TAiChatMessage; aResponse: TJSONObject; aRole, aText: string );
    procedure AiConnReceiveDataEnd( const Sender: TObject; aMsg: TAiChatMessage; aResponse: TJSONObject; aRole, aText: string );
    procedure AiConnError( Sender: TObject; const ErrorMsg: string; Exception: Exception; const AResponse: IHTTPResponse );
    procedure AiFunctions1ReadValueFromGBESSAction( Sender: TObject; FunctionAction: TFunctionActionItem; FunctionName: string; ToolCall: TAiToolsFunction; var Handled: Boolean );

  private
    FSelectedImage: string;
    FStopWatch: TStopwatch;
    FFirstReceivedData: Boolean;
    function BuildGBessSystemPrompt: string;
    function FindGBessRegister( AAddress: Word; out AInfo: TGBessRegisterInfo ): Boolean;
    function ReadGBessModbusRegister( ARegister: Word; out ARawValue: Word; out AError: string ): Boolean;
    function BuildGBessToolResponse( const AInfo: TGBessRegisterInfo; ARawValue: Word ): string;
    function BuildGBessToolError( ARegister: Integer; const AError: string ): string;
    function GBessCategoryColor( const ACategory: string ): TAlphaColor;
    procedure ClearLayoutUI;
    procedure ShowGBessValue( const AInfo: TGBessRegisterInfo; AValue: Double; AProgressPercent: Double; AHasProgress: Boolean );
    procedure QueueGBessValueDisplay( const AInfo: TGBessRegisterInfo; AValue: Double );
    function TryGetGBessProgressPercent( const AInfo: TGBessRegisterInfo; AValue: Double; out AProgressPercent: Double ): Boolean;

  public
    { Empty }

  end;


var
  Form1: TForm1;


implementation

{$R *.fmx}

const

  CGBessRegisters: array [ 0..18 ] of TGBessRegisterInfo = (
    ( Code: 'acv_in'; Description: 'AC Voltage Input'; UnitText: 'V'; Address: $5001; ScaleDivisor: 10.0; Category: 'input'; ShowProgress: False ),
    ( Code: 'aci_in'; Description: 'AC Current Input'; UnitText: 'A'; Address: $5002; ScaleDivisor: 10.0; Category: 'input'; ShowProgress: False ),
    ( Code: 'acp_in'; Description: 'AC Power Input'; UnitText: 'W'; Address: $5003; ScaleDivisor: 10.0; Category: 'input'; ShowProgress: False ),
    ( Code: 'acap_in'; Description: 'AC Apparent Power Input'; UnitText: 'VA'; Address: $5004; ScaleDivisor: 10.0; Category: 'input'; ShowProgress: False ),
    ( Code: 'acpf_in'; Description: 'AC Power Factor Input'; UnitText: '%'; Address: $5005; ScaleDivisor: 100.0; Category: 'input'; ShowProgress: False ),
    ( Code: 'dcv_batt'; Description: 'Battery Voltage'; UnitText: 'V'; Address: $5011; ScaleDivisor: 10.0; Category: 'battery'; ShowProgress: False ),
    ( Code: 'dci_batt_charge'; Description: 'Battery Charging Current'; UnitText: 'A'; Address: $5012; ScaleDivisor: 10.0; Category: 'battery'; ShowProgress: False ),
    ( Code: 'dcp_batt_charge'; Description: 'Battery Charging Power'; UnitText: 'W'; Address: $5013; ScaleDivisor: 10.0; Category: 'battery'; ShowProgress: False ),
    ( Code: 'dci_batt_discharge'; Description: 'Battery Discharging Current'; UnitText: 'A'; Address: $5014; ScaleDivisor: 10.0; Category: 'battery'; ShowProgress: False ),
    ( Code: 'dcp_batt_discharge'; Description: 'Battery Discharging Power'; UnitText: 'W'; Address: $5015; ScaleDivisor: 10.0; Category: 'battery'; ShowProgress: False ),
    ( Code: 'cap_batt_total'; Description: 'Battery Capacity Total'; UnitText: 'Ah'; Address: $5016; ScaleDivisor: 10.0; Category: 'battery'; ShowProgress: False ),
    ( Code: 'eff_batt'; Description: 'Battery Efficiency'; UnitText: '%'; Address: $5017; ScaleDivisor: 100.0; Category: 'battery'; ShowProgress: False ),
    ( Code: 'cap_batt_remain'; Description: 'Battery Capacity Remaining'; UnitText: 'Ah'; Address: $5018; ScaleDivisor: 10.0; Category: 'battery'; ShowProgress: True ),
    ( Code: 'soc_batt'; Description: 'Battery State of Charge'; UnitText: '%'; Address: $5019; ScaleDivisor: 100.0; Category: 'battery'; ShowProgress: True ),
    ( Code: 'acv_out'; Description: 'AC Voltage Output'; UnitText: 'V'; Address: $5021; ScaleDivisor: 10.0; Category: 'output'; ShowProgress: False ),
    ( Code: 'aci_out'; Description: 'AC Current Output'; UnitText: 'A'; Address: $5022; ScaleDivisor: 10.0; Category: 'output'; ShowProgress: False ),
    ( Code: 'acp_out'; Description: 'AC Power Output'; UnitText: 'W'; Address: $5023; ScaleDivisor: 10.0; Category: 'output'; ShowProgress: False ),
    ( Code: 'acap_out'; Description: 'AC Apparent Power Output'; UnitText: 'VA'; Address: $5024; ScaleDivisor: 10.0; Category: 'output'; ShowProgress: False ),
    ( Code: 'acpf_out'; Description: 'AC Power Factor Output'; UnitText: '%'; Address: $5025; ScaleDivisor: 100.0; Category: 'output'; ShowProgress: False )
  );


function ReadWordBE( const ABytes: TIdBytes; AOffset: Integer ): Word;
begin
  Result := ( Word( ABytes[ AOffset ] ) shl 8 ) or Word( ABytes[ AOffset + 1 ] );
end;


procedure WriteWordBE( var ABytes: TIdBytes; AOffset: Integer; AValue: Word );
begin
  ABytes[ AOffset ]     := Byte( AValue shr 8 );
  ABytes[ AOffset + 1 ] := Byte( AValue and $00FF );
end;


procedure TForm1.AiConnError( Sender: TObject; const ErrorMsg: string; Exception: Exception; const AResponse: IHTTPResponse );
begin
  TThread.Queue( nil, procedure
  begin
    MemoHistory.Lines.Add( 'Warning: ' + ErrorMsg );
    ButtonSend.Enabled    := true;
    AniIndicator1.Enabled := false;
  end );
end;

procedure TForm1.AiFunctions1ReadValueFromGBESSAction( Sender: TObject; FunctionAction: TFunctionActionItem; FunctionName: string; ToolCall: TAiToolsFunction; var Handled: Boolean );
begin
  var LRegisterText := ToolCall.Params.Values[ 'ModbusRegister' ];
  var LRegister     := StrToIntDef( LRegisterText, -1 );

  if ( LRegister < 0 ) or ( LRegister > High( Word ) ) then
  begin
    ToolCall.Response := BuildGBessToolError( LRegister, 'Invalid ModbusRegister parameter. Use a decimal register address between 0 and 65535.' );
    Handled := True;
    Exit;
  end;

  var LInfo: TGBessRegisterInfo;
  if not FindGBessRegister( Word( LRegister ), LInfo ) then
  begin
    ToolCall.Response := BuildGBessToolError( LRegister, 'Unknown G-BESS Modbus register.' );
    Handled := True;
    Exit;
  end;

  var LRawValue: Word;
  var LError: string;
  if not ReadGBessModbusRegister( Word( LRegister ), LRawValue, LError ) then
    ToolCall.Response := BuildGBessToolError( LRegister, LError )
  else
  begin
    ToolCall.Response := BuildGBessToolResponse( LInfo, LRawValue );
    QueueGBessValueDisplay( LInfo, LRawValue / LInfo.ScaleDivisor );
  end;

  Handled := True;
end;

procedure TForm1.AiConnReceiveData( const Sender: TObject; aMsg: TAiChatMessage; aResponse: TJSONObject; aRole, aText: string );
begin
  TThread.Queue( nil, procedure
  begin
    MemoHistory.BeginUpdate;
    if FFirstReceivedData then
      MemoHistory.Lines.Text := MemoHistory.Lines.Text + sLineBreak +
                                '[AI]: ' + aText
    else
      MemoHistory.Lines.Text := MemoHistory.Lines.Text + aText;
    MemoHistory.GoToTextEnd;
    MemoHistory.EndUpdate;
    FFirstReceivedData := false;
  end );
end;

procedure TForm1.AiConnReceiveDataEnd( const Sender: TObject; aMsg: TAiChatMessage; aResponse: TJSONObject; aRole, aText: string );
begin
  TThread.Queue( nil, procedure
  begin
    FStopWatch.Stop;
    var SElapsedTime      := Format( '[%.2f sec]', [ 0.001 * FStopWatch.ElapsedMilliseconds ] );
    ButtonSend.Enabled    := true;
    AniIndicator1.Enabled := false;
    AniIndicator1.Visible := false;

    MemoHistory.BeginUpdate;
    if FFirstReceivedData then
      MemoHistory.Lines.Text := MemoHistory.Lines.Text + sLineBreak +
                                '[AI]: ' + aText + sLineBreak +
                                SElapsedTime
    else
      MemoHistory.Lines.Text := MemoHistory.Lines.Text + sLineBreak +
                                SElapsedTime;
    MemoHistory.Lines.Add( '' );
    MemoHistory.GoToTextEnd;
    MemoHistory.EndUpdate;
  end );
end;

function TForm1.BuildGBessSystemPrompt: string;
begin
  Result :=
    '''
    You are A-HMI, an operator assistant for the G-BESS battery energy storage simulator.
    When the user asks for a live G-BESS value, map the requested signal to the Modbus register
    table below, call ReadValueFromGBESS with the decimal Modbus register address, then answer
    using the returned scaled value and unit.
    Do not invent live values. If the tool returns an error, explain the error briefly.
    G-BESS Modbus register map:
    - acv_in, AC Voltage Input, 0x5001, decimal 20481, V, raw/10
    - aci_in, AC Current Input, 0x5002, decimal 20482, A, raw/10
    - acp_in, AC Power Input, 0x5003, decimal 20483, W, raw/10
    - acap_in, AC Apparent Power Input, 0x5004, decimal 20484, VA, raw/10
    - acpf_in, AC Power Factor Input, 0x5005, decimal 20485, %, raw/100
    - dcv_batt, Battery Voltage, 0x5011, decimal 20497, V, raw/10
    - dci_batt_charge, Battery Charging Current, 0x5012, decimal 20498, A, raw/10
    - dcp_batt_charge, Battery Charging Power, 0x5013, decimal 20499, W, raw/10
    - dci_batt_discharge, Battery Discharging Current, 0x5014, decimal 20500, A, raw/10
    - dcp_batt_discharge, Battery Discharging Power, 0x5015, decimal 20501, W, raw/10
    - cap_batt_total, Battery Capacity Total, 0x5016, decimal 20502, Ah, raw/10
    - eff_batt, Battery Efficiency, 0x5017, decimal 20503, %, raw/100
    - cap_batt_remain, Battery Capacity Remaining, 0x5018, decimal 20504, Ah, raw/10
    - soc_batt, Battery State of Charge, 0x5019, decimal 20505, %, raw/100
    - acv_out, AC Voltage Output, 0x5021, decimal 20513, V, raw/10
    - aci_out, AC Current Output, 0x5022, decimal 20514, A, raw/10
    - acp_out, AC Power Output, 0x5023, decimal 20515, W, raw/10
    - acap_out, AC Apparent Power Output, 0x5024, decimal 20516, VA, raw/10
    - acpf_out, AC Power Factor Output, 0x5025, decimal 20517, %, raw/100
    Examples:
    - "AC input voltage" maps to acv_in register 20481.
    - "battery SOC" maps to soc_batt register 20505.
    - "output power factor" maps to acpf_out register 20517.
    ''';
end;

function TForm1.FindGBessRegister( AAddress: Word; out AInfo: TGBessRegisterInfo ): Boolean;
begin
  for var LInfo in CGBessRegisters do
    if LInfo.Address = AAddress then
    begin
      AInfo := LInfo;
      Exit( True );
    end;

  Result := False;
end;

function TForm1.ReadGBessModbusRegister( ARegister: Word; out ARawValue: Word; out AError: string ): Boolean;
begin
  Result := False;
  ARawValue := 0;
  AError := '';

  var LClient := TIdTCPClient.Create( nil );
  try
    try
      LClient.Host := SGBessHost;
      LClient.Port := IGBessModbusPort;
      LClient.ConnectTimeout := 3000;
      LClient.ReadTimeout := 3000;
      LClient.Connect;

      var LRequest: TIdBytes;
      SetLength( LRequest, 12 );
      WriteWordBE( LRequest, 0, 1 );          // transaction id
      WriteWordBE( LRequest, 2, 0 );          // protocol id
      WriteWordBE( LRequest, 4, 6 );          // unit id + PDU length
      LRequest[ 6 ] := 1;                     // unit id
      LRequest[ 7 ] := $03;                   // read holding registers
      WriteWordBE( LRequest, 8, ARegister );
      WriteWordBE( LRequest, 10, 1 );         // single register
      LClient.IOHandler.Write( LRequest );

      var LHeader: TIdBytes;
      LClient.IOHandler.ReadBytes( LHeader, 7, False );
      if Length( LHeader ) <> 7 then
      begin
        AError := 'Incomplete Modbus TCP response header from G-BESS.';
        Exit;
      end;

      var LLengthField := ReadWordBE( LHeader, 4 );
      if LLengthField < 2 then
      begin
        AError := 'Invalid Modbus TCP response length from G-BESS.';
        Exit;
      end;

      var LPdu: TIdBytes;
      LClient.IOHandler.ReadBytes( LPdu, LLengthField - 1, False );
      if Length( LPdu ) <> LLengthField - 1 then
      begin
        AError := 'Incomplete Modbus TCP response payload from G-BESS.';
        Exit;
      end;

      if ( Length( LPdu ) >= 2 ) and ( LPdu[ 0 ] = $83 ) then
      begin
        AError := Format( 'G-BESS returned Modbus exception code %d.', [ LPdu[ 1 ] ] );
        Exit;
      end;

      if ( Length( LPdu ) < 4 ) or ( LPdu[ 0 ] <> $03 ) or ( LPdu[ 1 ] <> 2 ) then
      begin
        AError := 'Unexpected Modbus response from G-BESS.';
        Exit;
      end;

      ARawValue := ReadWordBE( LPdu, 2 );
      Result := True;
    except
      on E: Exception do
        AError := 'Unable to read G-BESS at ' + SGBessHost + ':' + IGBessModbusPort.ToString + '. ' + E.Message;
    end;
  finally
    LClient.Free;
  end;
end;

function TForm1.BuildGBessToolResponse( const AInfo: TGBessRegisterInfo; ARawValue: Word ): string;
begin
  var LObj := TJSONObject.Create;
  try
    LObj.AddPair( 'ok', TJSONBool.Create( True ) );
    LObj.AddPair( 'register', TJSONNumber.Create( AInfo.Address ) );
    LObj.AddPair( 'register_hex', '0x' + IntToHex( AInfo.Address, 4 ) );
    LObj.AddPair( 'code', AInfo.Code );
    LObj.AddPair( 'description', AInfo.Description );
    LObj.AddPair( 'raw_value', TJSONNumber.Create( ARawValue ) );
    LObj.AddPair( 'scale_divisor', TJSONNumber.Create( AInfo.ScaleDivisor ) );
    LObj.AddPair( 'value', TJSONNumber.Create( ARawValue / AInfo.ScaleDivisor ) );
    LObj.AddPair( 'unit', AInfo.UnitText );
    Result := LObj.ToJSON;
  finally
    LObj.Free;
  end;
end;

function TForm1.BuildGBessToolError( ARegister: Integer; const AError: string ): string;
begin
  var LObj := TJSONObject.Create;
  try
    LObj.AddPair( 'ok', TJSONBool.Create( False ) );
    LObj.AddPair( 'register', TJSONNumber.Create( ARegister ) );
    LObj.AddPair( 'error', AError );
    Result := LObj.ToJSON;
  finally
    LObj.Free;
  end;
end;

function TForm1.GBessCategoryColor( const ACategory: string ): TAlphaColor;
begin
  if SameText( ACategory, 'input' ) then
    Result := TAlphaColors.Blue
  else if SameText( ACategory, 'output' ) then
    Result := TAlphaColors.Green
  else if SameText( ACategory, 'battery' ) then
    Result := TAlphaColors.Orange
  else
    Result := TAlphaColors.Black;
end;

procedure TForm1.ClearLayoutUI;
begin
  while LayoutUI.ChildrenCount > 0 do
    LayoutUI.Children[ 0 ].Free;
end;

procedure TForm1.ShowGBessValue( const AInfo: TGBessRegisterInfo; AValue: Double; AProgressPercent: Double; AHasProgress: Boolean );
begin
  ClearLayoutUI;

  var LMargin := 24.0;
  var LLabelHeight := Max( 48.0, LayoutUI.Height / 3.0 );
  var LNameWidth := Max( 260.0, LayoutUI.Width * 0.45 );
  var LValueLeft := LMargin + LNameWidth;
  var LValueWidth := Max( 120.0, LayoutUI.Width - LValueLeft - LMargin );
  var LFontSize := Max( 24.0, LLabelHeight * 0.55 );

  var LNameLabel := TLabel.Create( LayoutUI );
  LNameLabel.Parent := LayoutUI;
  LNameLabel.Position.X := LMargin;
  LNameLabel.Position.Y := LMargin;
  LNameLabel.Width := LNameWidth;
  LNameLabel.Height := LLabelHeight;
  LNameLabel.Text := AInfo.Description + ':';
  LNameLabel.StyledSettings := LNameLabel.StyledSettings - [ TStyledSetting.Size, TStyledSetting.Style, TStyledSetting.FontColor ];
  LNameLabel.Font.Size := LFontSize;
  LNameLabel.Font.Style := [ TFontStyle.fsBold ];
  LNameLabel.FontColor := GBessCategoryColor( AInfo.Category );

  var LValueLabel := TLabel.Create( LayoutUI );
  LValueLabel.Parent := LayoutUI;
  LValueLabel.Position.X := LValueLeft;
  LValueLabel.Position.Y := LMargin;
  LValueLabel.Width := LValueWidth;
  LValueLabel.Height := LLabelHeight;
  LValueLabel.Text := FormatFloat( '0.0##', AValue );
  LValueLabel.StyledSettings := LValueLabel.StyledSettings - [ TStyledSetting.Size, TStyledSetting.Style, TStyledSetting.FontColor ];
  LValueLabel.Font.Size := LFontSize;
  LValueLabel.Font.Style := [ TFontStyle.fsBold ];
  LValueLabel.FontColor := TAlphaColors.Black;

  if AHasProgress then
  begin
    var LProgressBar := TProgressBar.Create( LayoutUI );
    LProgressBar.Parent := LayoutUI;
    LProgressBar.Position.X := LMargin;
    LProgressBar.Position.Y := LMargin + LLabelHeight + 24;
    LProgressBar.Width := LayoutUI.Width - ( 2 * LMargin );
    LProgressBar.Height := Max( 28.0, LayoutUI.Height / 12.0 );
    LProgressBar.Min := 0;
    LProgressBar.Max := 100;
    LProgressBar.Value := EnsureRange( AProgressPercent, 0.0, 100.0 );
  end;
end;

procedure TForm1.QueueGBessValueDisplay( const AInfo: TGBessRegisterInfo; AValue: Double );
begin
  var LInfo := AInfo;
  var LValue: Double := AValue;
  var LProgressPercent: Double := 0.0;
  var LHasProgress := TryGetGBessProgressPercent( LInfo, LValue, LProgressPercent );

  TThread.Queue( nil, procedure
  begin
    ShowGBessValue( LInfo, LValue, LProgressPercent, LHasProgress );
  end );
end;

function TForm1.TryGetGBessProgressPercent( const AInfo: TGBessRegisterInfo; AValue: Double; out AProgressPercent: Double ): Boolean;
begin
  Result := False;
  AProgressPercent := 0.0;

  if not AInfo.ShowProgress then
    Exit;

  if SameText( AInfo.Code, 'soc_batt' ) then
  begin
    AProgressPercent := AValue;
    Exit( True );
  end;

  if SameText( AInfo.Code, 'cap_batt_remain' ) then
  begin
    var LTotalInfo: TGBessRegisterInfo;
    if not FindGBessRegister( $5016, LTotalInfo ) then
      Exit;

    var LRawTotal: Word;
    var LError: string;
    if not ReadGBessModbusRegister( LTotalInfo.Address, LRawTotal, LError ) then
      Exit;

    var LTotalValue := LRawTotal / LTotalInfo.ScaleDivisor;
    if LTotalValue <= 0 then
      Exit;

    AProgressPercent := 100.0 * AValue / LTotalValue;
    Exit( True );
  end;
end;

procedure TForm1.ButtonAttachClick( Sender: TObject );
begin
  OpenDialog1.Filter := 'Images|*.jpg;*.jpeg;*.png;*.gif;*.bmp;*.webp|All files|*.*';
  if OpenDialog1.Execute then
  begin
    FSelectedImage := OpenDialog1.FileName;
    ButtonAttach.Text := 'Attached:'#13 + TPath.GetFileName( FSelectedImage );
  end;
end;

procedure TForm1.ButtonSendClick( Sender: TObject );
begin
  var LPrompt := MemoPrompt.Lines.Text.Trim;
  if LPrompt.IsEmpty then
    Exit;

  { Update UI: disable controls and show spinner }
  ButtonSend.Enabled    := false;
  AniIndicator1.Visible := true;
  AniIndicator1.Enabled := true;
  MemoPrompt.Lines.Clear;
  MemoHistory.BeginUpdate;
  MemoHistory.Lines.Add( StringOfChar( '-', 80 ) );
  MemoHistory.Lines.Add( '[You]: ' + LPrompt );
  MemoHistory.GoToTextEnd;
  MemoHistory.EndUpdate;

  { Apply the selected model }
  AiOpenChat1.Model := ComboBoxModel.Text;
  AiOpenChat1.ModelConfig.Tool_Active := true;

  {-- Prepare file attachments ------------------------------------------------}
  var LHasImage := not FSelectedImage.IsEmpty and TFile.Exists( FSelectedImage );
  var LMediaFiles := TAiMediaFiles.Create; // owns its items
  if LHasImage then
  begin
    var LAttachment := TAiMediaFile.Create;
    LAttachment.LoadFromFile( FSelectedImage );
    LMediaFiles.Add( LAttachment );
    FSelectedImage := '';
    ButtonAttach.Text := 'Attach Image';
  end;

  {-- Asynchronous send -------------------------------------------------------}
  FFirstReceivedData := true;
  FStopWatch.Reset;
  FStopWatch.Start;
  TTask.Run( procedure
  begin
    try
      AiOpenChat1.AddMessageAndRun( LPrompt, 'user', LMediaFiles.ToMediaFileArray );
    finally
      TThread.Queue( nil, procedure
      begin
        LMediaFiles.Free;
      end );
    end;
  end );

end;

procedure TForm1.ComboBoxDriverChange( Sender: TObject );
begin
  Cursor := crHourGlass;
  var LModelsList: TStringList;
  try

    LModelsList := AiOpenChat1.GetModels;
    try

      if not LModelsList.IsEmpty then
      begin
        LModelsList.Sort;
        ComboBoxModel.Items.Clear;
        ComboBoxModel.Items.AddStrings( LModelsList );

        var LModelIndex := LModelsList.IndexOf( SOpenAIModel );
        ComboBoxModel.ItemIndex := if LModelIndex >= 0 then LModelIndex else 0;

        if LModelIndex < 0 then
          ShowMessageFmt( 'The model "%s" is not in the provider list.', [ SOpenAIModel ] );
      end
      else
        ShowMessage( 'The provider models list is empty.' );

    finally
      LModelsList.Free;
    end;


  finally
    Cursor := crDefault;
  end;
end;

procedure TForm1.ComboBoxModelChange( Sender: TObject );
begin
  if ComboBoxModel.ItemIndex >= 0 then
    AiOpenChat1.Model := ComboBoxModel.Text;
end;

procedure TForm1.FormCreate( Sender: TObject );
begin
  FStopWatch := TStopwatch.Create;
  AniIndicator1.Visible := false;

  { 1. Assign the model to the chat component }
  AiOpenChat1.Model := SOpenAIModel;
  AiOpenChat1.SystemPrompt.Text := BuildGBessSystemPrompt;

  { 2. Enable debug log }
  GLogDebug := true;

  { 4. Trigger the initial model list load }
  ComboBoxDriverChange( Self );
end;

procedure TForm1.FormDestroy( Sender: TObject );
begin
  { empty }
end;


end.
