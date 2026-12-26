program hontouniHelper;

uses
  Winapi.Windows,
  Vcl.Forms,
  UnitMain in 'UnitMain.pas' {FormMain},
  UnitMonitor in 'UnitMonitor.pas';

{$R *.res}

begin
  // 二重起動の防止(ハンドルはプロセス終了時に解放される)
  CreateMutex(nil, False, 'hontouniHelper_SingleInstance');
  if GetLastError = ERROR_ALREADY_EXISTS then
    Exit;

  Application.Initialize;
  Application.MainFormOnTaskbar := False;
  Application.ShowMainForm := False;
  Application.Title := APP_NAME;
  Application.CreateForm(TFormMain, FormMain);
  Application.Run;
end.
