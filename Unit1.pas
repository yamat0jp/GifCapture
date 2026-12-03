unit Unit1;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, System.Actions, Vcl.ActnList,
  Vcl.ToolWin, Vcl.ActnMan, Vcl.ActnCtrls, Vcl.PlatformDefaultStyleActnCtrls,
  Vcl.ExtCtrls, System.Generics.Collections, Vcl.Imaging.pngimage;

type
  TDataRecord = record
    sleeptime, shotsecond, shotcount: integer;
  end;

  TForm1 = class(TForm)
    ActionManager1: TActionManager;
    ActionToolBar1: TActionToolBar;
    Action1: TAction;
    Action2: TAction;
    Action3: TAction;
    Image1: TImage;
    Action4: TAction;
    Action5: TAction;
    procedure FormDestroy(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure Action1Execute(Sender: TObject);
    procedure Action2Execute(Sender: TObject);
    procedure Action4Execute(Sender: TObject);
    procedure Action5Execute(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
  private
    { Private 宣言 }
    List: TObjectList<TPngImage>;
    fname: string;
    procedure CaptureScreenToImage(out Bitmap: TBitmap);
  public
    { Public 宣言 }
  end;

var
  Form1: TForm1;

implementation

{$R *.dfm}

uses System.Threading, System.IOUtils, System.DateUtils,
  Unit2, OKCANCL2;

const
  title = 'Screen Capture %s';

var
  data: TDataRecord;
  [weak] task: ITask;

function RunConsoleCommand(const Command: string): Boolean;
var
  StartupInfo: TStartupInfo;
  ProcessInfo: TProcessInformation;
  CmdLine: string;
begin
  Result := False;

  // 構造体の初期化
  ZeroMemory(@StartupInfo, SizeOf(StartupInfo));
  StartupInfo.cb := SizeOf(StartupInfo);
  StartupInfo.dwFlags := STARTF_USESHOWWINDOW;
  StartupInfo.wShowWindow := SW_HIDE; // ウィンドウを非表示にする

  // CreateProcessは第2引数の文字列を書き換える可能性があるため、独立したメモリを確保
  CmdLine := Command;
  UniqueString(CmdLine);

  // プロセスの起動
  if CreateProcess(
    nil,
    PChar(CmdLine), // 実行するコマンド
    nil,
    nil,
    False,
    CREATE_NO_WINDOW, // コンソール画面を生成しないフラグ
    nil,
    nil, // 実行ディレクトリ（nilなら現在のディレクトリ）
    StartupInfo,
    ProcessInfo) then
  begin
    // プロセスが終了するまで待機する
    WaitForSingleObject(ProcessInfo.hProcess, INFINITE);

    // メモリリークを防ぐためにハンドルを閉じる
    CloseHandle(ProcessInfo.hProcess);
    CloseHandle(ProcessInfo.hThread);

    Result := True;
  end;
end;

procedure SavePngToAnimation(const pngs: array of TPngImage; const FileName: string);
var
  name, cmd: string;
begin
  name:=ExtractFilePath(FileName);
  for var i := 0 to High(pngs) do
    pngs[i].SaveToFile(String.Format(name+'%.3d.png',[i+1]));
  cmd:='ffmpeg -framerate %d -i %s%%03d.png -vcodec libx264 -pix_fmt yuv420p -crf 20 -r 30 '+FileName;
  RunConsoleCommand(String.Format(cmd,[data.shotcount,name]));
  for var i := 0 to High(pngs) do
    DeleteFile(String.Format(name+'%.3d.png',[i+1]));
end;

procedure TForm1.FormDestroy(Sender: TObject);
begin
  List.Free;
end;

procedure TForm1.FormCreate(Sender: TObject);
begin
  List:=TObjectList<TPngImage>.Create;
  data.sleeptime:=3000;
  data.shotsecond:=30;
  data.shotcount:=20;
end;

procedure TForm1.Action1Execute(Sender: TObject);
var
  s, path, targetFile: string;
  y, m, d, hour, minute, second, msec: Word;
  useCrop: Boolean;
  cropRect: TRect;
  totalFrames, sleepMs: Integer;
begin
  if Assigned(task) then
    Exit;

  useCrop := Action4.Checked;
  if useCrop then
  begin
    if Form2.ShowModal = mrCancel then
      Exit;
    cropRect := Form2.rect;
  end;

  Image1.Hide;
  List.Clear;
  Caption := Format(title, ['[準備中]']);

  DecodeDateTime(Now, y, m, d, hour, minute, second, msec);
  s := Format('ScreenShot-%u-%u-%u-%u%u%u.mp4', [y, m, d, hour, minute, second]);
  path := TPath.Combine(TPath.GetPicturesPath, 'ScreenShots');
  path := TPath.Combine(path, 'GifShot');
  targetFile := TPath.Combine(path, s);
  fname := targetFile;

  ForceDirectories(path);

  if data.sleeptime > 0 then
    Sleep(data.sleeptime);

  WindowState := TWindowState.wsMinimized;
  Caption := Format(title, ['撮影中']);
  Application.ProcessMessages;
  Sleep(200);

  totalFrames := data.shotsecond * data.shotcount;
  if data.shotcount > 0 then
    sleepMs := 1000 div data.shotcount
  else
    sleepMs := 100;

  task := TTask.Run(
    procedure
    var
      i: Integer;
      png: TPngImage;
      bmp, bmp2: TBitmap;
      canceled: Boolean;
    begin
      canceled := False;
      bmp2 := TBitmap.Create;
      try
        if useCrop then
          bmp2.SetSize(cropRect.Width, cropRect.Height);

        for i := 1 to totalFrames do
        begin
          if (task <> nil) and (task.Status = TTaskStatus.Canceled) then
          begin
            canceled := True;
            Break;
          end;

          bmp := nil;
          png := TPngImage.Create;
          try
            CaptureScreenToImage(bmp);
            try
              if useCrop then
              begin
                bmp2.Canvas.CopyRect(
                  TRect.Create(0, 0, bmp2.Width, bmp2.Height),
                  bmp.Canvas,
                  cropRect
                );
                png.Assign(bmp2);
              end
              else
                png.Assign(bmp);
            finally
              bmp.Free;
            end;
            List.Add(png);
          except
            png.Free;
            raise;
          end;

          if i < totalFrames then
            Sleep(sleepMs);
        end;
      finally
        bmp2.Free;
      end;

      TThread.Queue(nil,
        procedure
        begin
          if canceled then
          begin
            WindowState := TWindowState.wsNormal;
            Caption := Format(title, ['中断']);
            Image1.Show;
          end
          else
          begin
            Caption := Format(title, ['処理中']);
            WindowState := TWindowState.wsNormal;
          end;
        end);

      if canceled then
      begin
        List.Clear;
        Exit;
      end;
      try
        SavePngToAnimation(List.ToArray, targetFile);
        List.Clear;
        TThread.Queue(nil,
          procedure
          begin
            ShowMessage('完成');
            Caption := Format(title, ['']);
            Image1.Show;
          end);
      except
        on E: Exception do
        begin
          List.Clear;
          TThread.Queue(nil,
            procedure
            begin
              ShowMessage('保存エラー: ' + E.Message);
              Caption := Format(title, ['']);
              Image1.Show;
            end);
        end;
      end;
    end);
end;

procedure TForm1.Action2Execute(Sender: TObject);
begin
  Close;
end;

procedure TForm1.Action4Execute(Sender: TObject);
begin
  //
end;

procedure TForm1.Action5Execute(Sender: TObject);
begin
  with OKRightDlg do
  begin
    Updown1.Position:=data.sleeptime;
    Updown2.Position:=data.shotsecond;
    Updown3.Position:=data.shotcount;
    if ShowModal = mrOK then
    begin
      data.sleeptime:=UpDown1.Position;
      data.shotsecond:=UpDown2.Position;
      data.shotcount:=UpDown3.Position;
    end;
  end;
end;

procedure TForm1.CaptureScreenToImage(out Bitmap: TBitmap);
var
  DesktopDC, MemDC: HDC;
  DesktopHandle: HWND;
  rect: TRect;
begin
  // デスクトップのハンドルを取得
  DesktopHandle := GetDesktopWindow;
  // デスクトップのデバイスコンテキスト（DC）を取得
  DesktopDC := GetDC(DesktopHandle);
  try
    // デスクトップのサイズを取得
    GetWindowRect(DesktopHandle, rect);

    // メモリ上のデバイスコンテキストを作成
    MemDC := CreateCompatibleDC(DesktopDC);

    Bitmap := TBitmap.Create;
    try
      Bitmap.Width := rect.Width;
      Bitmap.Height := rect.Height;

      // ビットマップに描画
      SelectObject(MemDC, Bitmap.Handle);
      BitBlt(MemDC, 0, 0, rect.Width, rect.Height, DesktopDC, 0, 0, SRCCOPY);

    finally
      DeleteDC(MemDC);
    end;
  finally
    ReleaseDC(DesktopHandle, DesktopDC);
  end;
end;

procedure TForm1.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if Assigned(task) then
  begin
    CanClose:=false;
    task.Cancel;
  end;
end;

end.
