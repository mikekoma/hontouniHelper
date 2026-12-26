unit UnitMain;

// タスクトレイ常駐、ログ表示、ビューアの起動

interface

uses
  Winapi.Windows, Winapi.Messages, Winapi.ShellAPI, Winapi.TlHelp32,
  System.SysUtils, System.Classes, System.IOUtils, System.UITypes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.Menus,
  UnitMonitor;

const
  APP_NAME = '本当にヘルパー';

type
  TFormMain = class(TForm)
    MemoLog: TMemo;
    TrayIcon: TTrayIcon;
    PopupMenu: TPopupMenu;
    MenuHonto: TMenuItem;
    MenuPause: TMenuItem;
    MenuLog: TMenuItem;
    MenuSep: TMenuItem;
    MenuExit: TMenuItem;
    Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure MenuHontoClick(Sender: TObject);
    procedure MenuPauseClick(Sender: TObject);
    procedure MenuLogClick(Sender: TObject);
    procedure MenuExitClick(Sender: TObject);
    procedure TimerTimer(Sender: TObject);
  private
    FMonitor: THontoMonitor;
    FLogFile: string;
    procedure AddLog(const Msg: string);
    procedure StartHonto;
    procedure ShowBalloon(const Msg: string; Flags: TBalloonFlags);
    procedure UpdateTray;
  end;

var
  FormMain: TFormMain;

implementation

{$R *.dfm}

const
  HONTO_EXE = 'C:\Program Files (x86)\honto\Bookshelf.exe';
  MAX_LOG_LINES = 1000;

function IsProcessRunning(const ExeName: string): Boolean;
var
  Snap: THandle;
  Entry: TProcessEntry32;
  Found: Boolean;
begin
  Result := False;
  Snap := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if Snap = INVALID_HANDLE_VALUE then
    Exit;
  try
    Entry.dwSize := SizeOf(Entry);
    Found := Process32First(Snap, Entry);
    while Found do
    begin
      if SameText(string(Entry.szExeFile), ExeName) then
        Exit(True);
      Found := Process32Next(Snap, Entry);
    end;
  finally
    CloseHandle(Snap);
  end;
end;

// 単色の地に白で「次」と書いたアイコンを作る
function MakeIcon(Color: TColor): HICON;
var
  Bmp, Mask: TBitmap;
  Info: TIconInfo;
  Size: Integer;
  R: TRect;
  S: string;
begin
  Size := GetSystemMetrics(SM_CXICON);
  Bmp := TBitmap.Create;
  Mask := TBitmap.Create;
  try
    Bmp.PixelFormat := pf24bit;
    Bmp.SetSize(Size, Size);
    Bmp.Canvas.Brush.Color := Color;
    Bmp.Canvas.FillRect(Rect(0, 0, Size, Size));
    Bmp.Canvas.Font.Name := 'Yu Gothic UI';
    Bmp.Canvas.Font.Style := [fsBold];
    Bmp.Canvas.Font.Height := -(Size * 3 div 4);
    Bmp.Canvas.Font.Color := clWhite;
    R := Rect(0, 0, Size, Size);
    S := '次';
    Bmp.Canvas.TextRect(R, S, [tfCenter, tfVerticalCenter, tfSingleLine]);

    Mask.PixelFormat := pf1bit;
    Mask.SetSize(Size, Size);
    Mask.Canvas.Brush.Color := clBlack;  // 0 = 不透明
    Mask.Canvas.FillRect(Rect(0, 0, Size, Size));

    Info := Default(TIconInfo);
    Info.fIcon := True;
    Info.hbmMask := Mask.Handle;
    Info.hbmColor := Bmp.Handle;
    Result := CreateIconIndirect(Info);
  finally
    Mask.Free;
    Bmp.Free;
  end;
end;

procedure TFormMain.FormCreate(Sender: TObject);
begin
  Caption := APP_NAME + ' ログ';
  MenuHonto.Caption := 'ビューアを起動(&V)';
  MenuPause.Caption := '一時停止(&P)';
  MenuLog.Caption := 'ログを表示(&L)';
  MenuExit.Caption := '終了(&X)';
  FLogFile := ChangeFileExt(ParamStr(0), '.log');

  FMonitor := THontoMonitor.Create;
  FMonitor.OnLog := AddLog;
  UpdateTray;
  TrayIcon.Visible := True;

  AddLog(APP_NAME + 'を開始');
  Timer.Enabled := True;
end;

procedure TFormMain.FormDestroy(Sender: TObject);
begin
  Timer.Enabled := False;
  AddLog(APP_NAME + 'を終了');
  FMonitor.Free;
end;

procedure TFormMain.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  // 閉じるボタンでは終了せず、トレイに残す
  // (メインフォームは caHide でもアプリが終了するので、caNone にして自分で隠す)
  Action := caNone;
  Hide;
end;

procedure TFormMain.AddLog(const Msg: string);
var
  Line: string;
begin
  Line := FormatDateTime('yyyy/mm/dd hh:nn:ss.zzz', Now) + ' ' + Msg;
  if MemoLog.Lines.Count >= MAX_LOG_LINES then
    MemoLog.Lines.Delete(0);
  MemoLog.Lines.Add(Line);
  try
    TFile.AppendAllText(FLogFile, Line + sLineBreak, TEncoding.UTF8);
  except
    on EInOutError do ;    // ログを書けなくても動作は続ける
    on EFOpenError do ;
    on EFCreateError do ;
  end;
end;

procedure TFormMain.ShowBalloon(const Msg: string; Flags: TBalloonFlags);
begin
  TrayIcon.BalloonTitle := APP_NAME;
  TrayIcon.BalloonHint := Msg;
  TrayIcon.BalloonFlags := Flags;
  TrayIcon.ShowBalloonHint;
end;

procedure TFormMain.StartHonto;
begin
  if IsProcessRunning(ExtractFileName(HONTO_EXE)) then
  begin
    AddLog('ビューアは起動済み');
    ShowBalloon('ビューアはすでに起動しています', bfInfo);
  end
  else if ShellExecute(0, 'open', PChar(HONTO_EXE), nil,
    PChar(ExtractFilePath(HONTO_EXE)), SW_SHOWNORMAL) > 32 then
    AddLog('ビューアを起動')
  else
  begin
    AddLog('ビューアを起動できません: ' + HONTO_EXE);
    ShowBalloon('ビューアを起動できません', bfError);
  end;
end;

procedure TFormMain.UpdateTray;
begin
  if MenuPause.Checked then
  begin
    TrayIcon.Icon.Handle := MakeIcon(clGray);
    TrayIcon.Hint := APP_NAME + '(一時停止中)';
  end
  else
  begin
    TrayIcon.Icon.Handle := MakeIcon($00B06020);
    TrayIcon.Hint := APP_NAME;
  end;
end;

procedure TFormMain.MenuHontoClick(Sender: TObject);
begin
  StartHonto;
end;

procedure TFormMain.MenuPauseClick(Sender: TObject);
begin
  MenuPause.Checked := not MenuPause.Checked;
  UpdateTray;
  if MenuPause.Checked then
    AddLog('一時停止')
  else
    AddLog('再開');
end;

procedure TFormMain.MenuLogClick(Sender: TObject);
begin
  Show;
  WindowState := wsNormal;
  Application.BringToFront;
end;

procedure TFormMain.MenuExitClick(Sender: TObject);
begin
  Application.Terminate;
end;

procedure TFormMain.TimerTimer(Sender: TObject);
begin
  FMonitor.Poll(MenuPause.Checked);
end;

end.
