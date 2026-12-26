unit UnitMonitor;

// honto ビューア(DNPIV.exe)のウィンドウを監視し、必要なボタンを押す

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Types,
  System.Generics.Collections, System.Generics.Defaults;

const
  VIEWER_SUFFIX = ' - ImageViewer';
  BOOK_LOG_PREFIX = '本を検出: ';   // ログ画面の履歴はこの記録から作る

type
  TLogEvent = procedure(const Msg: string) of object;

  TViewerState = record
    Done: Boolean;        // 全画面化の処理が済んだ(以後は触らない)
    Tries: Integer;       // クリックした回数
    ReadyTick: UInt64;    // 押せる状態になった時刻(0 = まだ)
    ClickTick: UInt64;    // 最後にクリックした時刻
  end;

  THontoMonitor = class
  private
    FViewers: TDictionary<HWND, TViewerState>;
    FFirstPoll: Boolean;
    FNextButton: HWND;    // 表示中の「続きを読む」
    FNextTries: Integer;
    FNextTick: UInt64;    // 検出または最後にクリックした時刻
    FOnLog: TLogEvent;
    procedure Log(const Msg: string);
    procedure PollViewer(Wnd: HWND; Paused: Boolean);
    procedure PollNextButton(Button: HWND; Paused: Boolean);
    procedure RemoveClosedViewers;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Poll(Paused: Boolean);
    property OnLog: TLogEvent read FOnLog write FOnLog;
  end;

implementation

const
  VIEWER_EXE = 'DNPIV.exe';
  POPUP_TITLE = 'PopupForm';
  NEXT_CAPTION = '続きを読む';
  BUTTON_CLASS = 'WindowsForms10.BUTTON';
  FULLSCREEN_INDEX = 3;   // ツールバーの左から 4 番目(0 始まり)
  STABLE_MS = 500;        // 表示されてから押すまでの待ち時間
  RETRY_MS = 3000;        // 効かなかったときに押し直すまでの時間
  MAX_FULLSCREEN_TRIES = 2;
  MAX_NEXT_TRIES = 3;

// Winapi.Windows に宣言がないもの
const
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;

function QueryFullProcessImageName(Process: THandle; Flags: DWORD; ExeName: PChar;
  var Size: DWORD): BOOL; stdcall; external kernel32 name 'QueryFullProcessImageNameW';

function EnumProc(Wnd: HWND; Param: LPARAM): BOOL; stdcall;
begin
  TList<HWND>(Param).Add(Wnd);
  Result := True;
end;

function WndText(Wnd: HWND): string;
var
  Buf: array[0..511] of Char;
begin
  SetString(Result, Buf, GetWindowText(Wnd, Buf, Length(Buf)));
end;

function WndClass(Wnd: HWND): string;
var
  Buf: array[0..255] of Char;
begin
  SetString(Result, Buf, GetClassName(Wnd, Buf, Length(Buf)));
end;

function WndRect(Wnd: HWND): TRect;
begin
  if not GetWindowRect(Wnd, Result) then
    Result := TRect.Empty;
end;

function IsViewerProcess(Wnd: HWND): Boolean;
var
  Pid, Len: DWORD;
  Proc: THandle;
  Buf: array[0..1023] of Char;
begin
  Result := False;
  Pid := 0;
  GetWindowThreadProcessId(Wnd, @Pid);
  Proc := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, Pid);
  if Proc = 0 then
    Exit;
  try
    Len := Length(Buf);
    if QueryFullProcessImageName(Proc, 0, Buf, Len) then
      Result := SameText(ExtractFileName(string(Buf)), VIEWER_EXE);
  finally
    CloseHandle(Proc);
  end;
end;

// 全画面のときはタイトルバーがない
function IsFullScreen(Wnd: HWND): Boolean;
begin
  Result := (GetWindowLong(Wnd, GWL_STYLE) and WS_CAPTION) <> WS_CAPTION;
end;

function IsButton(Wnd: HWND): Boolean;
begin
  Result := IsWindowVisible(Wnd) and WndClass(Wnd).StartsWith(BUTTON_CLASS);
end;

// ポップアップ内の「続きを読む」。なければ 0
function FindNextButton(Popup: HWND): HWND;
var
  Kids: TList<HWND>;
  Wnd: HWND;
begin
  Result := 0;
  Kids := TList<HWND>.Create;
  try
    EnumChildWindows(Popup, @EnumProc, LPARAM(Kids));
    for Wnd in Kids do
      if IsButton(Wnd) and (WndText(Wnd) = NEXT_CAPTION) then
        Exit(Wnd);
  finally
    Kids.Free;
  end;
end;

// 上部ツールバーの左から 4 番目のボタン。なければ 0
function FindFullScreenButton(Viewer: HWND): HWND;
var
  Buttons: TList<HWND>;
  Bar, Wnd: HWND;
  R: TRect;
begin
  Result := 0;
  R := WndRect(Viewer);
  Buttons := TList<HWND>.Create;
  try
    Bar := GetWindow(Viewer, GW_CHILD);
    while Bar <> 0 do
    begin
      // 下部のバーにもボタンが並んでいるので、上半分にあるものだけを見る
      if IsWindowVisible(Bar) and (WndRect(Bar).Bottom < (R.Top + R.Bottom) div 2) then
      begin
        Buttons.Clear;
        Wnd := GetWindow(Bar, GW_CHILD);
        while Wnd <> 0 do
        begin
          if IsButton(Wnd) then
            Buttons.Add(Wnd);
          Wnd := GetWindow(Wnd, GW_HWNDNEXT);
        end;
        if Buttons.Count > FULLSCREEN_INDEX then
        begin
          Buttons.Sort(TComparer<HWND>.Construct(
            function(const A, B: HWND): Integer
            begin
              Result := WndRect(A).Left - WndRect(B).Left;
            end));
          Exit(Buttons[FULLSCREEN_INDEX]);
        end;
      end;
      Bar := GetWindow(Bar, GW_HWNDNEXT);
    end;
  finally
    Buttons.Free;
  end;
end;

{ THontoMonitor }

constructor THontoMonitor.Create;
begin
  inherited;
  FViewers := TDictionary<HWND, TViewerState>.Create;
  FFirstPoll := True;
end;

destructor THontoMonitor.Destroy;
begin
  FViewers.Free;
  inherited;
end;

procedure THontoMonitor.Log(const Msg: string);
begin
  if Assigned(FOnLog) then
    FOnLog(Msg);
end;

procedure THontoMonitor.Poll(Paused: Boolean);
var
  Tops: TList<HWND>;
  Wnd, NextButton: HWND;
  Title: string;
begin
  NextButton := 0;
  Tops := TList<HWND>.Create;
  try
    EnumWindows(@EnumProc, LPARAM(Tops));
    for Wnd in Tops do
    begin
      if not IsWindowVisible(Wnd) then
        Continue;
      Title := WndText(Wnd);
      if Title.EndsWith(VIEWER_SUFFIX) then
      begin
        if IsViewerProcess(Wnd) then
          PollViewer(Wnd, Paused);
      end
      else if (NextButton = 0) and (Title = POPUP_TITLE) and IsViewerProcess(Wnd) then
        NextButton := FindNextButton(Wnd);
    end;
  finally
    Tops.Free;
  end;
  PollNextButton(NextButton, Paused);
  RemoveClosedViewers;
  FFirstPoll := False;
end;

procedure THontoMonitor.PollViewer(Wnd: HWND; Paused: Boolean);
var
  State: TViewerState;
  Button: HWND;
  Now: UInt64;
begin
  if not FViewers.TryGetValue(Wnd, State) then
  begin
    State := Default(TViewerState);
    // 起動前や一時停止中に開いた本は、そのままにする
    State.Done := FFirstPoll or Paused;
    Log(BOOK_LOG_PREFIX + WndText(Wnd));
  end;

  if not State.Done and not Paused then
  begin
    Now := GetTickCount64;
    if IsFullScreen(Wnd) then
    begin
      State.Done := True;
      Log('全画面になっています');
    end
    else if (State.Tries = 0) or (Now - State.ClickTick >= RETRY_MS) then
    begin
      Button := 0;
      if IsWindowEnabled(Wnd) then
        Button := FindFullScreenButton(Wnd);
      if (Button = 0) or not IsWindowEnabled(Button) then
        State.ReadyTick := 0
      else if State.ReadyTick = 0 then
        State.ReadyTick := Now
      else if Now - State.ReadyTick >= STABLE_MS then
      begin
        if State.Tries >= MAX_FULLSCREEN_TRIES then
        begin
          State.Done := True;
          Log('全画面にできませんでした');
        end
        else
        begin
          Inc(State.Tries);
          State.ClickTick := Now;
          PostMessage(Button, BM_CLICK, 0, 0);
          Log(Format('全画面ボタンを押しました(%d 回目)', [State.Tries]));
        end;
      end;
    end;
  end;
  FViewers.AddOrSetValue(Wnd, State);
end;

procedure THontoMonitor.PollNextButton(Button: HWND; Paused: Boolean);
var
  Wait: UInt64;
begin
  if Button <> FNextButton then
  begin
    if Button <> 0 then
      Log('「続きを読む」を検出')
    else if FNextTries > 0 then
      Log('「続きを読む」が閉じました');
    FNextButton := Button;
    FNextTries := 0;
    FNextTick := GetTickCount64;
    Exit;
  end;
  if (Button = 0) or Paused or (FNextTries > MAX_NEXT_TRIES) then
    Exit;

  if FNextTries = 0 then
    Wait := STABLE_MS
  else
    Wait := RETRY_MS;
  if (GetTickCount64 - FNextTick < Wait) or not IsWindowEnabled(Button) then
    Exit;

  FNextTick := GetTickCount64;
  Inc(FNextTries);
  if FNextTries > MAX_NEXT_TRIES then
    Log('「続きを読む」が反応しないため、押すのをやめました')
  else
  begin
    PostMessage(Button, BM_CLICK, 0, 0);
    Log(Format('「続きを読む」を押しました(%d 回目)', [FNextTries]));
  end;
end;

procedure THontoMonitor.RemoveClosedViewers;
var
  Wnd: HWND;
begin
  for Wnd in FViewers.Keys.ToArray do
    if not IsWindow(Wnd) then
      FViewers.Remove(Wnd);
end;

end.
