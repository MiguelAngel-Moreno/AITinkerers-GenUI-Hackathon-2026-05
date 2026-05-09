program A_HMI;

uses
  System.StartUpCopy,
  FMX.Forms,
  A_HMI_MainForm in 'A_HMI_MainForm.pas' {Form1};

{$R *.res}

begin
  Application.Initialize;
  Application.CreateForm(TForm1, Form1);
  Application.Run;
end.
