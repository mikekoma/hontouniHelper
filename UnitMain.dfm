object FormMain: TFormMain
  Left = 0
  Top = 0
  Caption = 'hontouniHelper'
  ClientHeight = 360
  ClientWidth = 640
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Yu Gothic UI'
  Font.Style = []
  Position = poScreenCenter
  OnClose = FormClose
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  TextHeight = 15
  object MemoLog: TMemo
    Left = 0
    Top = 0
    Width = 640
    Height = 319
    Align = alClient
    ReadOnly = True
    ScrollBars = ssBoth
    TabOrder = 0
    WordWrap = False
  end
  object PanelBottom: TPanel
    Left = 0
    Top = 319
    Width = 640
    Height = 41
    Align = alBottom
    BevelOuter = bvNone
    ShowCaption = False
    TabOrder = 1
    object ButtonClear: TButton
      Left = 8
      Top = 8
      Width = 110
      Height = 25
      Caption = 'Clear'
      TabOrder = 0
      OnClick = ButtonClearClick
    end
  end
  object TrayIcon: TTrayIcon
    PopupMenu = PopupMenu
    OnDblClick = MenuLogClick
    Left = 40
    Top = 40
  end
  object PopupMenu: TPopupMenu
    AutoHotkeys = maManual
    Left = 120
    Top = 40
    object MenuLastBook: TMenuItem
      Caption = 'LastBook'
      Enabled = False
      Visible = False
    end
    object MenuLastBookSep: TMenuItem
      Caption = '-'
      Visible = False
    end
    object MenuHonto: TMenuItem
      Caption = 'Viewer'
      OnClick = MenuHontoClick
    end
    object MenuCloseViewer: TMenuItem
      Caption = 'CloseViewer'
      OnClick = MenuCloseViewerClick
    end
    object MenuPause: TMenuItem
      Caption = 'Pause'
      OnClick = MenuPauseClick
    end
    object MenuLog: TMenuItem
      Caption = 'Log'
      OnClick = MenuLogClick
    end
    object MenuRecord: TMenuItem
      Caption = 'Record'
      OnClick = MenuRecordClick
    end
    object MenuSep: TMenuItem
      Caption = '-'
    end
    object MenuVersion: TMenuItem
      Caption = 'Version'
      Enabled = False
    end
    object MenuExit: TMenuItem
      Caption = 'Exit'
      OnClick = MenuExitClick
    end
  end
  object Timer: TTimer
    Enabled = False
    Interval = 200
    OnTimer = TimerTimer
    Left = 200
    Top = 40
  end
end
