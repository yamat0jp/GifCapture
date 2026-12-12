object Form1: TForm1
  Left = 0
  Top = 0
  BorderIcons = [biSystemMenu, biMinimize]
  BorderStyle = bsSingle
  Caption = 'GifCapture'
  ClientHeight = 201
  ClientWidth = 328
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  FormStyle = fsStayOnTop
  OnCloseQuery = FormCloseQuery
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  TextHeight = 15
  object Label1: TLabel
    Left = 24
    Top = 56
    Width = 250
    Height = 45
    Caption = 
      'ffmpeg'#12398#12452#12531#12473#12488#12540#12523#12392#12497#12473#12398#35373#23450#12364#24517#35201#12391#12377#12290#13#10#12500#12463#12481#12515'/ScreenShots/GifShot/'#12395'mp4'#12501#12449#12452#12523#12434#20316#12426#12414 +
      #12377#12290
    WordWrap = True
  end
  object ActionToolBar1: TActionToolBar
    Left = 0
    Top = 0
    Width = 328
    Height = 25
    ActionManager = ActionManager1
    Caption = 'ActionToolBar1'
    Color = clMenuBar
    ColorMap.DisabledFontColor = 10461087
    ColorMap.HighlightColor = clWhite
    ColorMap.BtnSelectedFont = clBlack
    ColorMap.UnusedColor = clWhite
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clBlack
    Font.Height = -12
    Font.Name = 'Segoe UI'
    Font.Style = []
    ParentFont = False
    Spacing = 0
  end
  object ActionManager1: TActionManager
    ActionBars = <
      item
        Items = <
          item
            Action = Action1
            Caption = #23455#34892'(&W)'
          end
          item
            Action = Action4
            Caption = #36984#25246#31684#22258'(&X)'
          end
          item
            Caption = '-'
          end
          item
            Action = Action5
            Caption = #35373#23450'(&V)'
          end
          item
            Action = Action3
            Caption = #38283#12367'(&Z)'
          end
          item
            Caption = '-'
          end
          item
            Action = Action2
            Caption = #32066#20102'(&Y)'
          end>
        ActionBar = ActionToolBar1
      end
      item
      end>
    Left = 224
    Top = 96
    StyleName = 'Platform Default'
    object Action1: TAction
      Caption = #23455#34892
      OnExecute = Action1Execute
    end
    object Action3: TAction
      Caption = #38283#12367
    end
    object Action2: TAction
      Caption = #32066#20102
      OnExecute = Action2Execute
    end
    object Action4: TAction
      AutoCheck = True
      Caption = #36984#25246#31684#22258
      Checked = True
      OnExecute = Action4Execute
    end
    object Action5: TAction
      Caption = #35373#23450
      OnExecute = Action5Execute
    end
  end
end
