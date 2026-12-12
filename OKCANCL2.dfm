object OKRightDlg: TOKRightDlg
  Left = 227
  Top = 108
  BorderStyle = bsDialog
  Caption = #12480#12452#12450#12525#12464
  ClientHeight = 179
  ClientWidth = 384
  Color = clBtnFace
  ParentFont = True
  Position = poMainFormCenter
  OnCreate = FormCreate
  TextHeight = 15
  object Bevel1: TBevel
    Left = 8
    Top = 10
    Width = 281
    Height = 161
    Shape = bsFrame
  end
  object Label1: TLabel
    Left = 312
    Top = 88
    Width = 43
    Height = 15
    Caption = 'ver 1.8.1'
  end
  object Label2: TLabel
    Left = 24
    Top = 27
    Width = 75
    Height = 15
    Caption = #38283#22987#24453#12385#26178#38291
  end
  object Label3: TLabel
    Left = 180
    Top = 27
    Width = 28
    Height = 15
    Caption = 'msec'
  end
  object Label4: TLabel
    Left = 24
    Top = 70
    Width = 52
    Height = 15
    Caption = #25774#20687#26178#38291
  end
  object Label5: TLabel
    Left = 24
    Top = 115
    Width = 71
    Height = 15
    Caption = #12501#12524#12540#12512#12524#12540#12488
  end
  object Label6: TLabel
    Left = 180
    Top = 70
    Width = 17
    Height = 15
    Caption = 'sec'
  end
  object Label7: TLabel
    Left = 180
    Top = 115
    Width = 16
    Height = 15
    Caption = 'fps'
  end
  object OKBtn: TButton
    Left = 300
    Top = 8
    Width = 75
    Height = 25
    Caption = 'OK'
    Default = True
    ModalResult = 1
    TabOrder = 0
  end
  object CancelBtn: TButton
    Left = 300
    Top = 38
    Width = 75
    Height = 25
    Cancel = True
    Caption = #12461#12515#12531#12475#12523
    ModalResult = 2
    TabOrder = 1
  end
  object Edit1: TEdit
    Left = 105
    Top = 24
    Width = 53
    Height = 23
    TabOrder = 2
    Text = '0'
  end
  object UpDown1: TUpDown
    Left = 158
    Top = 24
    Width = 16
    Height = 23
    Associate = Edit1
    Max = 10000
    Increment = 100
    TabOrder = 3
  end
  object Edit2: TEdit
    Left = 106
    Top = 67
    Width = 52
    Height = 23
    TabOrder = 4
    Text = '0'
  end
  object Edit3: TEdit
    Left = 106
    Top = 112
    Width = 52
    Height = 23
    TabOrder = 5
    Text = '20'
  end
  object UpDown2: TUpDown
    Left = 158
    Top = 67
    Width = 16
    Height = 23
    Associate = Edit2
    TabOrder = 6
  end
  object UpDown3: TUpDown
    Left = 158
    Top = 112
    Width = 16
    Height = 23
    Associate = Edit3
    Min = 5
    Max = 60
    Increment = 10
    Position = 20
    TabOrder = 7
  end
  object CheckBox1: TCheckBox
    Left = 229
    Top = 70
    Width = 52
    Height = 17
    Caption = #28961#26399
    TabOrder = 8
    OnClick = CheckBox1Click
  end
end
