unit OKCANCL2;

interface

uses Winapi.Windows, System.SysUtils, System.Classes, Vcl.Graphics, Vcl.Forms,
  Vcl.Controls, Vcl.StdCtrls, Vcl.Buttons, Vcl.ExtCtrls, Vcl.ComCtrls;

type
  TOKRightDlg = class(TForm)
    OKBtn: TButton;
    CancelBtn: TButton;
    Bevel1: TBevel;
    Label1: TLabel;
    Label2: TLabel;
    Edit1: TEdit;
    UpDown1: TUpDown;
    Label3: TLabel;
    Edit2: TEdit;
    Edit3: TEdit;
    Label4: TLabel;
    Label5: TLabel;
    UpDown2: TUpDown;
    UpDown3: TUpDown;
    Label6: TLabel;
    Label7: TLabel;
    CheckBox1: TCheckBox;
    procedure FormCreate(Sender: TObject);
    procedure CheckBox1Click(Sender: TObject);
  private
    { Private 宣言 }
  public
    { Public 宣言 }
  end;

var
  OKRightDlg: TOKRightDlg;

implementation

{$R *.dfm}

uses Unit1;

procedure TOKRightDlg.FormCreate(Sender: TObject);
begin
  UpDown1.Position := data.sleeptime;
  UpDown2.Position := data.shotsecond;
  UpDown3.Position := data.shotcount;
  CheckBox1.Checked:=Form1.CheckBool;
end;

procedure TOKRightDlg.CheckBox1Click(Sender: TObject);
var
  bool: Boolean;
begin
  bool:=not CheckBox1.Checked;
  Edit2.Enabled:=bool;
  UpDown2.Enabled:=bool;
end;

end.
