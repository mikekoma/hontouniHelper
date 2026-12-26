unit UnitMain;

// タスクトレイ常駐、ログ表示、ビューアの起動

interface

uses
  Winapi.Windows, Winapi.Messages, Winapi.ShellAPI, Winapi.TlHelp32,
  System.SysUtils, System.Classes, System.IOUtils, System.IniFiles, System.UITypes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.Menus,
  UnitMonitor;

const
  APP_NAME = '本当にヘルパー';

type
  TFormMain = class(TForm)
    MemoLog: TMemo;
    TrayIcon: TTrayIcon;
    PopupMenu: TPopupMenu;
    MenuLastBook: TMenuItem;
    MenuLastBookSep: TMenuItem;
    MenuHonto: TMenuItem;
    MenuPause: TMenuItem;
    MenuLog: TMenuItem;
    MenuRecord: TMenuItem;
    MenuSep: TMenuItem;
    MenuVersion: TMenuItem;
    MenuExit: TMenuItem;
    Timer: TTimer;
    PanelBottom: TPanel;
    ButtonClear: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure MenuHontoClick(Sender: TObject);
    procedure MenuPauseClick(Sender: TObject);
    procedure MenuLogClick(Sender: TObject);
    procedure MenuRecordClick(Sender: TObject);
    procedure MenuExitClick(Sender: TObject);
    procedure TimerTimer(Sender: TObject);
    procedure ButtonClearClick(Sender: TObject);
  private
    FMonitor: THontoMonitor;
    FLogFile: string;
    FIniFile: string;
    FLogCount: Integer;   // ログファイルの行数
    FLastBook: string;    // 履歴の一番上の本
    procedure AddLog(const Msg: string);
    procedure AddHistory(const Line: string);
    procedure LoadHistory;
    procedure ShowLastBook(const Book: string);
    procedure TrimLogFile;
    procedure LoadSettings;
    procedure SaveSettings;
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
  MAX_LOG_LINES = 3000;
  LOG_TIME_FORMAT = 'yyyy/mm/dd hh:nn:ss.zzz';
  HISTORY_TIME_LEN = Length('yyyy/mm/dd hh:nn');   // 履歴には分まで表示する
  INI_SECTION = 'Log';
  INI_RECORD = 'Enabled';
  MAX_MENU_TITLE = 40;   // メニューに表示するタイトルの長さ

// 本を開いた記録からタイトルを取り出す。ほかの記録なら空文字列
function BookTitle(const Msg: string): string;
begin
  if not Msg.StartsWith(BOOK_LOG_PREFIX) then
    Exit('');
  Result := Msg.Substring(Length(BOOK_LOG_PREFIX));
  if Result.EndsWith(VIEWER_SUFFIX) then
    Result := Result.Substring(0, Length(Result) - Length(VIEWER_SUFFIX));
end;

// exe のバージョン情報(app.rc)から「1.2.3」の形で返す
function AppVersion: string;
var
  Major, Minor, Build: Cardinal;
begin
  if GetProductVersion(ParamStr(0), Major, Minor, Build) then
    Result := Format('%d.%d.%d', [Major, Minor, Build])
  else
    Result := '不明';
end;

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
  MenuVersion.Caption := 'バージョン ' + AppVersion;
  MenuExit.Caption := '終了(&X)';
  MenuRecord.Caption := 'ログを記録(&R)';
  ButtonClear.Caption := 'ログをクリア(&C)';
  FLogFile := ChangeFileExt(ParamStr(0), '.log');
  FIniFile := ChangeFileExt(ParamStr(0), '.ini');
  LoadSettings;
  LoadHistory;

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
  Line, Book: string;
begin
  // メニューの表示は、記録がオフでも更新する(ファイルには残らない)
  Book := BookTitle(Msg);
  if Book <> '' then
    ShowLastBook(Book);

  if not MenuRecord.Checked then
    Exit;
  Line := FormatDateTime(LOG_TIME_FORMAT, Now) + ' ' + Msg;
  AddHistory(Line);
  try
    TFile.AppendAllText(FLogFile, Line + sLineBreak, TEncoding.UTF8);
    Inc(FLogCount);
    if FLogCount > MAX_LOG_LINES then
      TrimLogFile;
  except
    on EInOutError do ;    // ログを書けなくても動作は続ける
    on EStreamError do ;
    on EEncodingError do ;
  end;
end;

// ログの 1 行が本を開いた記録なら、履歴の一番上に加える
procedure TFormMain.AddHistory(const Line: string);
var
  Book, Item: string;
begin
  Book := BookTitle(Line.Substring(Length(LOG_TIME_FORMAT) + 1));
  if Book = '' then
    Exit;

  Item := Line.Substring(0, HISTORY_TIME_LEN) + '  ' + Book;
  // 同じ本が続くときは 1 行にまとめ、時刻を新しいほうにする
  if (MemoLog.Lines.Count > 0) and (Book = FLastBook) then
    MemoLog.Lines[0] := Item
  else
    MemoLog.Lines.Insert(0, Item);
  FLastBook := Book;
end;

procedure TFormMain.LoadHistory;
var
  Lines: TStringList;
  Line: string;
begin
  if not TFile.Exists(FLogFile) then
    Exit;
  Lines := TStringList.Create;
  try
    try
      Lines.LoadFromFile(FLogFile, TEncoding.UTF8);
    except
      on EStreamError do ;    // 読めなければ履歴なしで始める
      on EEncodingError do ;
    end;
    FLogCount := Lines.Count;
    MemoLog.Lines.BeginUpdate;
    try
      for Line in Lines do
        AddHistory(Line);
    finally
      MemoLog.Lines.EndUpdate;
    end;
  finally
    Lines.Free;
  end;
  // 記録がオフなら、ログの最後の本が最後に読んだ本とは限らないので表示しない
  if MenuRecord.Checked then
    ShowLastBook(FLastBook);
end;

// 最後に読んでいた本をメニューに表示する。空文字列なら項目を隠す
procedure TFormMain.ShowLastBook(const Book: string);
var
  S: string;
begin
  S := Book;
  if Length(S) > MAX_MENU_TITLE then
    S := S.Substring(0, MAX_MENU_TITLE) + '…';
  MenuLastBook.Caption := '最後の本: ' + S.Replace('&', '&&');
  MenuLastBook.Visible := Book <> '';
  MenuLastBookSep.Visible := Book <> '';
end;

// 上限を超えた分を、古いほうから削除する
procedure TFormMain.TrimLogFile;
var
  Lines: TStringList;
begin
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(FLogFile, TEncoding.UTF8);
    if Lines.Count > MAX_LOG_LINES then
    begin
      while Lines.Count > MAX_LOG_LINES do
        Lines.Delete(0);
      Lines.SaveToFile(FLogFile, TEncoding.UTF8);
    end;
    FLogCount := Lines.Count;
  finally
    Lines.Free;
  end;
end;

procedure TFormMain.LoadSettings;
var
  Ini: TIniFile;
begin
  Ini := TIniFile.Create(FIniFile);
  try
    MenuRecord.Checked := Ini.ReadBool(INI_SECTION, INI_RECORD, True);
  finally
    Ini.Free;
  end;
end;

procedure TFormMain.SaveSettings;
var
  Ini: TIniFile;
begin
  Ini := TIniFile.Create(FIniFile);
  try
    try
      Ini.WriteBool(INI_SECTION, INI_RECORD, MenuRecord.Checked);
    except
      on EIniFileException do
        ShowBalloon('設定を保存できません', bfError);
    end;
  finally
    Ini.Free;
  end;
end;

procedure TFormMain.MenuRecordClick(Sender: TObject);
begin
  if MenuRecord.Checked then
  begin
    AddLog('ログの記録を停止');
    MenuRecord.Checked := False;
  end
  else
  begin
    MenuRecord.Checked := True;
    AddLog('ログの記録を開始');
  end;
  SaveSettings;
end;

procedure TFormMain.ButtonClearClick(Sender: TObject);
begin
  if Application.MessageBox('開いた本の履歴とログファイルを消去します。よろしいですか？',
    APP_NAME, MB_YESNO or MB_ICONQUESTION or MB_DEFBUTTON2) <> IDYES then
    Exit;
  try
    if TFile.Exists(FLogFile) then
      TFile.Delete(FLogFile);
  except
    on E: EInOutError do
    begin
      Application.MessageBox(PChar('ログファイルを消去できません' + sLineBreak + E.Message),
        APP_NAME, MB_OK or MB_ICONERROR);
      Exit;
    end;
  end;
  FLogCount := 0;
  FLastBook := '';
  ShowLastBook('');
  MemoLog.Clear;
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
