unit Unit1;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, System.Actions, Vcl.ActnList,
  Vcl.ToolWin, Vcl.ActnMan, Vcl.ActnCtrls, Vcl.PlatformDefaultStyleActnCtrls,
  Vcl.ExtCtrls, System.Generics.Collections, Vcl.Imaging.pngimage, Vcl.StdCtrls;

type
  TDataRecord = record
    sleeptime, shotsecond, shotcount: Integer;
  end;

  TForm1 = class(TForm)
    ActionManager1: TActionManager;
    ActionToolBar1: TActionToolBar;
    Action1: TAction;
    Action2: TAction;
    Action3: TAction;
    Action4: TAction;
    Action5: TAction;
    Label1: TLabel;
    procedure FormDestroy(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure Action1Execute(Sender: TObject);
    procedure Action2Execute(Sender: TObject);
    procedure Action4Execute(Sender: TObject);
    procedure Action5Execute(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
  private
    List: TObjectList<TPngImage>;
    fname: string;
    procedure CaptureScreenToImage(out Bitmap: TBitmap);
  public
  end;

var
  Form1: TForm1;

implementation

{$R *.dfm}

uses
  System.Threading, System.IOUtils, System.DateUtils,
  Unit2, OKCANCL2;

const
  title = 'Screen Capture %s';

var
  data: TDataRecord;
  task: ITask; // [weak] を削除して強参照で保持

function RunConsoleCommand(const Command: string): Boolean;
var
  StartupInfo: TStartupInfo;
  ProcessInfo: TProcessInformation;
  CmdLine: string;
begin
  Result := False;

  ZeroMemory(@StartupInfo, SizeOf(StartupInfo));
  StartupInfo.cb := SizeOf(StartupInfo);
  StartupInfo.dwFlags := STARTF_USESHOWWINDOW;
  StartupInfo.wShowWindow := SW_HIDE;

  CmdLine := Command;
  UniqueString(CmdLine);

  if CreateProcess(
    nil,
    PChar(CmdLine),
    nil,
    nil,
    False,
    CREATE_NO_WINDOW,
    nil,
    nil,
    StartupInfo,
    ProcessInfo) then
  begin
    WaitForSingleObject(ProcessInfo.hProcess, INFINITE);
    CloseHandle(ProcessInfo.hProcess);
    CloseHandle(ProcessInfo.hThread);
    Result := True;
  end;
end;

procedure SavePngToAnimation(const pngs: TArray<TPngImage>; const FileName: string; Framerate: Integer);
var
  dirPath, cmd: string;
begin
  if Length(pngs) = 0 then
    Exit;

  dirPath := IncludeTrailingPathDelimiter(ExtractFilePath(FileName));

  for var i := 0 to High(pngs) do
    pngs[i].SaveToFile(Format('%s%.3d.png', [dirPath, i + 1]));

  // パスに空白が含まれても動作するよう "" で囲む
  cmd := Format('ffmpeg -y -framerate %d -i "%s%%03d.png" -c:v libx264 -pix_fmt yuv420p -crf 20 -r 30 "%s"',
    [Framerate, dirPath, FileName]);
  RunConsoleCommand(cmd);

  for var i := 0 to High(pngs) do
    DeleteFile(Format('%s%.3d.png', [dirPath, i + 1]));
end;

procedure TForm1.FormDestroy(Sender: TObject);
begin
  List.Free;
end;

procedure TForm1.FormCreate(Sender: TObject);
begin
  List := TObjectList<TPngImage>.Create;
  data.sleeptime := 3000;
  data.shotsecond := 30;
  data.shotcount := 20;
end;

procedure TForm1.Action1Execute(Sender: TObject);
var
  s, path, targetFile: string;
  y, m, d, hour, minute, second, msec: Word;
  useCrop: Boolean;
  cropRect: TRect;
  totalFrames, sleepMs, fps, waitMs: Integer;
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

  List.Clear;
  Caption := Format(title, ['[準備中]']);

  DecodeDateTime(Now, y, m, d, hour, minute, second, msec);
  s := Format('ScreenShot-%.4u-%.2u-%.2u-%.2u%.2u%.2u.mp4', [y, m, d, hour, minute, second]);
  path := TPath.Combine(TPath.GetPicturesPath, 'ScreenShots');
  path := TPath.Combine(path, 'GifShot');
  targetFile := TPath.Combine(path, s);
  fname := targetFile;

  ForceDirectories(path);

  // 録画中に設定が変わっても影響しないようローカル変数にコピー
  waitMs := data.sleeptime;
  fps := data.shotcount;
  if fps <= 0 then
    fps := 10;
  totalFrames := data.shotsecond * fps;
  sleepMs := 1000 div fps;

  if waitMs > 0 then
    Sleep(waitMs);

  WindowState := TWindowState.wsMinimized;
  Caption := Format(title, ['撮影中']);
  Application.ProcessMessages;
  Sleep(200);

  task := TTask.Run(
    procedure
    var
      canceled: Boolean;
      bmp, bmp2: TBitmap;
      png: TPngImage;
      currentTask: ITask;
    begin
      currentTask := task;
      canceled := False;
      bmp2 := TBitmap.Create;
      try
        if useCrop then
          bmp2.SetSize(cropRect.Width, cropRect.Height);

        for var i := 1 to totalFrames do
        begin
          if (currentTask <> nil) and (currentTask.Status = TTaskStatus.Canceled) then
          begin
            canceled := True;
            Break;
          end;

          bmp := nil;
          png := TPngImage.Create;
          try
            CaptureScreenToImage(bmp);
            if useCrop then
            begin
              bmp.Canvas.Lock;
              bmp2.Canvas.Lock;
              try
                bmp2.Canvas.CopyRect(
                  TRect.Create(0, 0, bmp2.Width, bmp2.Height),
                  bmp.Canvas,
                  cropRect);
              finally
                bmp2.Canvas.Unlock;
                bmp.Canvas.Unlock;
              end;
              png.Assign(bmp2);
            end
            else
              png.Assign(bmp);

            List.Add(png);
          except
            png.Free;
            raise;
          end;
          bmp.Free;

          if i < totalFrames then
            Sleep(sleepMs);
        end;
      finally
        bmp2.Free;
      end;

      TThread.Queue(nil,
        procedure
        begin
          WindowState := TWindowState.wsNormal;
          if canceled then
            Caption := Format(title, ['中断'])
          else
            Caption := Format(title, ['処理中']);
        end);

      if canceled then
      begin
        TThread.Queue(nil,
          procedure
          begin
            List.Clear;
            task := nil;
          end);
        Exit;
      end;

      try
        SavePngToAnimation(List.ToArray, targetFile, fps);
        TThread.Queue(nil,
          procedure
          begin
            List.Clear;
            task := nil;
            ShowMessage('完成');
            Caption := Format(title, ['']);
          end);
      except
        on E: Exception do
        begin
          TThread.Queue(nil,
            procedure
            begin
              List.Clear;
              task := nil;
              ShowMessage('保存エラー: ' + E.Message);
              Caption := Format(title, ['']);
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
    UpDown1.Position := data.sleeptime;
    UpDown2.Position := data.shotsecond;
    UpDown3.Position := data.shotcount;
    if ShowModal = mrOK then
    begin
      data.sleeptime := UpDown1.Position;
      data.shotsecond := UpDown2.Position;
      data.shotcount := UpDown3.Position;
    end;
  end;
end;

procedure TForm1.CaptureScreenToImage(out Bitmap: TBitmap);
var
  DesktopDC, MemDC: HDC;
  DesktopHandle: HWND;
  OldObj: HGDIOBJ;
  rect: TRect;
begin
  DesktopHandle := GetDesktopWindow;
  DesktopDC := GetDC(DesktopHandle);
  try
    GetWindowRect(DesktopHandle, rect);

    MemDC := CreateCompatibleDC(DesktopDC);
    try
      Bitmap := TBitmap.Create;
      Bitmap.Width := rect.Width;
      Bitmap.Height := rect.Height;

      // 元のGDIオブジェクトを保持して解放前に戻す
      OldObj := SelectObject(MemDC, Bitmap.Handle);
      try
        BitBlt(MemDC, 0, 0, rect.Width, rect.Height, DesktopDC, 0, 0, SRCCOPY);
      finally
        SelectObject(MemDC, OldObj);
      end;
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
    CanClose := False;
    task.Cancel;
  end;
end;

end.
