unit Unit1;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, System.Actions, Vcl.ActnList,
  Vcl.ToolWin, Vcl.ActnMan, Vcl.ActnCtrls, Vcl.PlatformDefaultStyleActnCtrls,
  Vcl.ExtCtrls, System.Generics.Collections, Vcl.StdCtrls, System.SyncObjs,
  System.Threading, Winapi.D3D11, Winapi.Dxgi, Winapi.Dxgi1_2, Winapi.DxgiFormat, Winapi.D3DCommon;

type
  TDataRecord = record
    sleeptime, shotsecond, shotcount: Integer;
  end;

  /// <summary>
  /// Desktop Duplication API (DXGI 1.2) を用いた高速画面キャプチャクラス
  /// </summary>
  TDxgiScreenCapturer = class
  private
    FDevice: ID3D11Device;
    FContext: ID3D11DeviceContext;
    FDuplication: IDXGIOutputDuplication;
    FStagingTex: ID3D11Texture2D;
    FWidth: Integer;
    FHeight: Integer;
    FLastFrame: TBytes;
    procedure CreateStagingTexture(Width, Height: Integer; Format: DXGI_FORMAT);
  public
    constructor Create(OutputIndex: UINT = 0);
    destructor Destroy; override;

    function CaptureFrame(out RawBgra: TBytes; out OutWidth, OutHeight: Integer;
      const CropRect: TRect; UseCrop: Boolean = False;
      TimeoutMs: UINT = 16): Boolean;

    /// <summary>
    /// 初回タイムアウト時にGDIで取得したフレームをキャッシュへ補完する
    /// </summary>
    procedure SeedInitialFrame(const RawBgra: TBytes);

    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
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
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure Action1Execute(Sender: TObject);
    procedure Action2Execute(Sender: TObject);
    procedure Action4Execute(Sender: TObject);
    procedure Action5Execute(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
  private
    fname: string;
    FTask: ITask;
    FCancelEvent: TEvent;
    FDefaultAction1Caption: string;
    procedure SetRunningUI(IsRunning: Boolean; const StatusText: string = '');
    procedure CancelCapture;
    procedure CaptureScreenToRawBgraGdi(out RawBgra: TBytes; out OutWidth, OutHeight: Integer;
      UseCrop: Boolean; const CropRect: TRect);
  public
  end;

var
  Form1: TForm1;

implementation

{$R *.dfm}

uses
  System.IOUtils, System.DateUtils, System.Diagnostics, System.Math,
  Unit2, OKCANCL2;

const
  title = 'Screen Capture %s';
  DXGI_ERROR_ACCESS_LOST  = HRESULT($887A0026);
  DXGI_ERROR_WAIT_TIMEOUT = HRESULT($887A0027);

var
  data: TDataRecord;
  CachedEncoder: string = '';

{ TDxgiScreenCapturer }

constructor TDxgiScreenCapturer.Create(OutputIndex: UINT);
const
  FeatureLevels: array[0..1] of D3D_FEATURE_LEVEL = (
    D3D_FEATURE_LEVEL_11_0,
    D3D_FEATURE_LEVEL_10_1
  );
var
  hr: HRESULT;
  FeatureLevel: D3D_FEATURE_LEVEL;
  DxgiDevice: IDXGIDevice;
  DxgiAdapter: IDXGIAdapter;
  DxgiOutput: IDXGIOutput;
  DxgiOutput1: IDXGIOutput1;
  OutDesc: DXGI_OUTPUT_DESC;
begin
  inherited Create;

  hr := D3D11CreateDevice(
    nil,
    D3D_DRIVER_TYPE_HARDWARE,
    0,
    D3D11_CREATE_DEVICE_BGRA_SUPPORT,
    @FeatureLevels[0],
    Length(FeatureLevels),
    D3D11_SDK_VERSION,
    FDevice,
    FeatureLevel,
    FContext
  );
  if Failed(hr) then
    raise Exception.CreateFmt('D3D11CreateDevice failed: 0x%.8x', [hr]);

  if Failed(FDevice.QueryInterface(IDXGIDevice, DxgiDevice)) then
    raise Exception.Create('IDXGIDevice query failed');

  if Failed(DxgiDevice.GetAdapter(DxgiAdapter)) then
    raise Exception.Create('GetAdapter failed');

  hr := DxgiAdapter.EnumOutputs(OutputIndex, DxgiOutput);
  if Failed(hr) then
    raise Exception.CreateFmt('EnumOutputs(%d) failed: 0x%.8x', [OutputIndex, hr]);

  DxgiOutput.GetDesc(OutDesc);
  FWidth := OutDesc.DesktopCoordinates.Width;
  FHeight := OutDesc.DesktopCoordinates.Height;

  if Failed(DxgiOutput.QueryInterface(IDXGIOutput1, DxgiOutput1)) then
    raise Exception.Create('IDXGIOutput1 query failed');

  hr := DxgiOutput1.DuplicateOutput(FDevice, FDuplication);
  if Failed(hr) then
    raise Exception.CreateFmt('DuplicateOutput failed: 0x%.8x', [hr]);

  CreateStagingTexture(FWidth, FHeight, DXGI_FORMAT_B8G8R8A8_UNORM);
end;

destructor TDxgiScreenCapturer.Destroy;
begin
  FDuplication := nil;
  FStagingTex := nil;
  FContext := nil;
  FDevice := nil;
  inherited;
end;

procedure TDxgiScreenCapturer.CreateStagingTexture(Width, Height: Integer; Format: DXGI_FORMAT);
var
  Desc: D3D11_TEXTURE2D_DESC;
  hr: HRESULT;
begin
  ZeroMemory(@Desc, SizeOf(Desc));
  Desc.Width := Width;
  Desc.Height := Height;
  Desc.MipLevels := 1;
  Desc.ArraySize := 1;
  Desc.Format := Format;
  Desc.SampleDesc.Count := 1;
  Desc.Usage := D3D11_USAGE_STAGING;
  Desc.CPUAccessFlags := D3D11_CPU_ACCESS_READ;

  hr := FDevice.CreateTexture2D(Desc, nil, FStagingTex);
  if Failed(hr) then
    raise Exception.CreateFmt('CreateTexture2D(Staging) failed: 0x%.8x', [hr]);
end;

procedure TDxgiScreenCapturer.SeedInitialFrame(const RawBgra: TBytes);
begin
  FLastFrame := Copy(RawBgra);
end;

function TDxgiScreenCapturer.CaptureFrame(out RawBgra: TBytes; out OutWidth, OutHeight: Integer;
  const CropRect: TRect; UseCrop: Boolean; TimeoutMs: UINT): Boolean;
var
  hr: HRESULT;
  FrameInfo: DXGI_OUTDUPL_FRAME_INFO;
  DesktopResource: IDXGIResource;
  AcquiredTex: ID3D11Texture2D;
  Mapped: D3D11_MAPPED_SUBRESOURCE;
  TargetRect: TRect;
  RowBytes, y: Integer;
  SrcPtr, DstPtr: PByte;
begin
  Result := False;

  if UseCrop then
  begin
    TargetRect := CropRect;
    TargetRect.NormalizeRect;
    TargetRect.Intersect(TRect.Create(0, 0, FWidth, FHeight));
    if TargetRect.IsEmpty then
      Exit(False);
  end
  else
    TargetRect := TRect.Create(0, 0, FWidth, FHeight);

  OutWidth := TargetRect.Width;
  OutHeight := TargetRect.Height;
  RowBytes := OutWidth * 4;

  hr := FDuplication.AcquireNextFrame(TimeoutMs, FrameInfo, DesktopResource);

  if hr = DXGI_ERROR_WAIT_TIMEOUT then
  begin
    if Length(FLastFrame) = RowBytes * OutHeight then
    begin
      RawBgra := Copy(FLastFrame);
      Exit(True);
    end;
    Exit(False);
  end;

  if Failed(hr) then
    Exit(False);

  try
    if Failed(DesktopResource.QueryInterface(ID3D11Texture2D, AcquiredTex)) then
      Exit(False);

    FContext.CopyResource(FStagingTex, AcquiredTex);

    hr := FContext.Map(FStagingTex, 0, D3D11_MAP_READ, 0, Mapped);
    if Succeeded(hr) then
    begin
      try
        SetLength(FLastFrame, RowBytes * OutHeight);

        SrcPtr := PByte(Mapped.pData) + (TargetRect.Top * Integer(Mapped.RowPitch)) + (TargetRect.Left * 4);
        DstPtr := @FLastFrame[0];

        for y := 0 to OutHeight - 1 do
        begin
          Move(SrcPtr^, DstPtr^, RowBytes);
          Inc(SrcPtr, Mapped.RowPitch);
          Inc(DstPtr, RowBytes);
        end;

        RawBgra := Copy(FLastFrame);
        Result := True;
      finally
        FContext.Unmap(FStagingTex, 0);
      end;
    end;
  finally
    DesktopResource := nil;
    FDuplication.ReleaseFrame;
  end;
end;

{ Helper Functions }

function TestEncoderAvailable(const EncoderName: string): Boolean;
var
  StartupInfo: TStartupInfo;
  ProcessInfo: TProcessInformation;
  CmdLine: string;
  ExitCode: DWORD;
begin
  Result := False;

  ZeroMemory(@StartupInfo, SizeOf(StartupInfo));
  StartupInfo.cb := SizeOf(StartupInfo);
  StartupInfo.dwFlags := STARTF_USESHOWWINDOW;
  StartupInfo.wShowWindow := SW_HIDE;

  CmdLine := Format(
    'ffmpeg -hide_banner -loglevel error -f lavfi -i color=c=black:s=256x256:d=0.1 -vframes 1 -c:v %s -f null -',
    [EncoderName]);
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
    try
      if WaitForSingleObject(ProcessInfo.hProcess, 5000) = WAIT_OBJECT_0 then
      begin
        if GetExitCodeProcess(ProcessInfo.hProcess, ExitCode) then
          Result := (ExitCode = 0);
      end
      else
        TerminateProcess(ProcessInfo.hProcess, 1);
    finally
      CloseHandle(ProcessInfo.hProcess);
      CloseHandle(ProcessInfo.hThread);
    end;
  end;
end;

function DetectBestVideoEncoder: string;
const
  HardwareEncoders: array[0..2] of string = ('h264_nvenc', 'h264_qsv', 'h264_amf');
var
  enc: string;
begin
  if CachedEncoder <> '' then
    Exit(CachedEncoder);

  for enc in HardwareEncoders do
  begin
    if TestEncoderAvailable(enc) then
    begin
      CachedEncoder := enc;
      Exit(CachedEncoder);
    end;
  end;

  CachedEncoder := 'libx264';
  Result := CachedEncoder;
end;

function BuildFfmpegCommand(Width, Height, Fps: Integer; const OutputFile: string): string;
var
  Encoder, CodecArgs: string;
begin
  Encoder := DetectBestVideoEncoder;

  if Encoder = 'h264_nvenc' then
    CodecArgs := '-c:v h264_nvenc -preset p4 -rc vbr -cq 22 -b:v 0 -pix_fmt yuv420p'
  else if Encoder = 'h264_qsv' then
    CodecArgs := '-c:v h264_qsv -preset faster -global_quality 22 -pix_fmt yuv420p'
  else if Encoder = 'h264_amf' then
    CodecArgs := '-c:v h264_amf -quality speed -rc cqp -qp_i 22 -qp_p 22 -pix_fmt yuv420p'
  else
    CodecArgs := '-c:v libx264 -preset fast -threads 0 -crf 20 -pix_fmt yuv420p';

  Result := Format(
    'ffmpeg -y -f rawvideo -pixel_format bgra -video_size %dx%d -framerate %d -i - ' +
    '-vf "pad=ceil(iw/2)*2:ceil(ih/2)*2" %s -r 30 "%s"',
    [Width, Height, Fps, CodecArgs, OutputFile]);
end;

function StartFfmpegPipeProcess(const Command: string; out ProcessInfo: TProcessInformation;
  out hStdInWrite: THandle): Boolean;
var
  SecAttr: TSecurityAttributes;
  StartupInfo: TStartupInfo;
  hStdInRead, hNulOut: THandle;
  CmdLine: string;
begin
  Result := False;
  hStdInWrite := 0;
  ZeroMemory(@ProcessInfo, SizeOf(ProcessInfo));

  ZeroMemory(@SecAttr, SizeOf(SecAttr));
  SecAttr.nLength := SizeOf(SecAttr);
  SecAttr.bInheritHandle := True;
  SecAttr.lpSecurityDescriptor := nil;

  if not CreatePipe(hStdInRead, hStdInWrite, @SecAttr, 1024 * 1024 * 8) then
    Exit;

  SetHandleInformation(hStdInWrite, HANDLE_FLAG_INHERIT, 0);

  hNulOut := CreateFile('NUL', GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE,
    @SecAttr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);

  ZeroMemory(@StartupInfo, SizeOf(StartupInfo));
  StartupInfo.cb := SizeOf(StartupInfo);
  StartupInfo.dwFlags := STARTF_USESHOWWINDOW or STARTF_USESTDHANDLES;
  StartupInfo.wShowWindow := SW_HIDE;
  StartupInfo.hStdInput := hStdInRead;
  StartupInfo.hStdOutput := hNulOut;
  StartupInfo.hStdError := hNulOut;

  CmdLine := Command;
  UniqueString(CmdLine);

  if CreateProcess(
    nil,
    PChar(CmdLine),
    nil,
    nil,
    True,
    CREATE_NO_WINDOW,
    nil,
    nil,
    StartupInfo,
    ProcessInfo) then
  begin
    Result := True;
  end
  else
  begin
    CloseHandle(hStdInWrite);
    hStdInWrite := 0;
  end;

  CloseHandle(hStdInRead);
  if hNulOut <> INVALID_HANDLE_VALUE then
    CloseHandle(hNulOut);
end;

function WriteAllToPipe(hPipe: THandle; const Buffer: TBytes): Boolean;
var
  BytesWritten, Remaining: DWORD;
  Ptr: PByte;
begin
  Result := False;
  if Length(Buffer) = 0 then
    Exit(True);

  Remaining := Length(Buffer);
  Ptr := @Buffer[0];

  while Remaining > 0 do
  begin
    if not WriteFile(hPipe, Ptr^, Remaining, BytesWritten, nil) then
      Exit;
    if BytesWritten = 0 then
      Exit;
    Inc(Ptr, BytesWritten);
    Dec(Remaining, BytesWritten);
  end;

  Result := True;
end;

{ TForm1 }

procedure TForm1.FormCreate(Sender: TObject);
begin
  data.sleeptime := 3000;
  data.shotsecond := 30;
  data.shotcount := 20;
  FCancelEvent := TEvent.Create(nil, True, False, '');
  FDefaultAction1Caption := Action1.Caption;
  Caption := Format(title, ['']);
end;

procedure TForm1.FormDestroy(Sender: TObject);
begin
  FCancelEvent.Free;
end;

procedure TForm1.SetRunningUI(IsRunning: Boolean; const StatusText: string);
begin
  if IsRunning then
    Action1.Caption := '中止'
  else
    Action1.Caption := FDefaultAction1Caption;

  Action4.Enabled := not IsRunning;
  Action5.Enabled := not IsRunning;
  Caption := Format(title, [StatusText]);
end;

procedure TForm1.CancelCapture;
begin
  if Assigned(FTask) then
  begin
    Caption := Format(title, ['[中断処理中...]']);
    FCancelEvent.SetEvent;
    FTask.Cancel;
  end;
end;

procedure TForm1.Action1Execute(Sender: TObject);
var
  s, path, targetFile: string;
  y, m, d, hour, minute, second, msec: Word;
  useCrop: Boolean;
  cropRect: TRect;
  totalFrames, fps, waitMs: Integer;
  frameIntervalMs: Double;
begin
  // 実行中（待機中・撮影中）に再クリックされた場合は即座にキャンセル
  if Assigned(FTask) then
  begin
    CancelCapture;
    Exit;
  end;

  useCrop := Action4.Checked;
  if useCrop then
  begin
    if Form2.ShowModal = mrCancel then
      Exit;
    cropRect := Form2.rect;
  end;

  DecodeDateTime(Now, y, m, d, hour, minute, second, msec);
  s := Format('ScreenShot-%.4u-%.2u-%.2u-%.2u%.2u%.2u.mp4', [y, m, d, hour, minute, second]);
  path := TPath.Combine(TPath.GetPicturesPath, 'ScreenShots');
  path := TPath.Combine(path, 'GifShot');
  targetFile := TPath.Combine(path, s);
  fname := targetFile;

  ForceDirectories(path);

  waitMs := data.sleeptime;
  fps := data.shotcount;
  if fps <= 0 then
    fps := 10;
  totalFrames := data.shotsecond * fps;
  frameIntervalMs := 1000.0 / fps;

  FCancelEvent.ResetEvent;
  SetRunningUI(True, if waitMs > 0 then '[待機中]' else '[撮影中]');

  FTask := TTask.Run(
    procedure
    var
      canceled, pipeStarted, writeOk, useDxgi, captured: Boolean;
      dxgi: TDxgiScreenCapturer;
      queue: TThreadedQueue<TBytes>;
      writerTask: ITask;
      ProcInfo: TProcessInformation;
      hStdInWrite: THandle;
      sw: TStopwatch;
      nextFrameTimeMs, remainMs: Double;
      rawFrame: TBytes;
      vidW, vidH: Integer;
      cmd, errorMsg: string;
    begin
      canceled := False;
      pipeStarted := False;
      hStdInWrite := 0;
      dxgi := nil;
      errorMsg := '';

      try
        // 1. 開始前の待機フェーズ（UIを止めず、キャンセル時は即座に抜ける）
        if waitMs > 0 then
        begin
          if FCancelEvent.WaitFor(waitMs) = wrSignaled then
            canceled := True;
        end;

        if not canceled then
        begin
          // ウィンドウを最小化して画面描画が落ち着くのを少し待つ（ここもキャンセル可能）
          TThread.Synchronize(nil,
            procedure
            begin
              WindowState := TWindowState.wsMinimized;
              SetRunningUI(True, '[撮影中]');
            end);

          if FCancelEvent.WaitFor(200) = wrSignaled then
            canceled := True;
        end;

        // 2. キャプチャ＆エンコードフェーズ
        if not canceled then
        begin
          try
            dxgi := TDxgiScreenCapturer.Create(0);
            useDxgi := True;
          except
            useDxgi := False;
          end;

          // プッシュにも有限タイムアウト(2000ms)を設定し、パイプ異常時のデッドロックを防止
          queue := TThreadedQueue<TBytes>.Create(16, 2000, 500);
          try
            try
              sw := TStopwatch.StartNew;
              for var i := 1 to totalFrames do
              begin
                if FCancelEvent.WaitFor(0) = wrSignaled then
                begin
                  canceled := True;
                  Break;
                end;

                captured := False;
                if useDxgi then
                  captured := dxgi.CaptureFrame(rawFrame, vidW, vidH, cropRect, useCrop,
                    IfThen(i = 1, 100, 8));

                // 初回フレームがタイムアウトした場合はGDIで補完し、DXGIキャッシュにも登録
                if not captured then
                begin
                  CaptureScreenToRawBgraGdi(rawFrame, vidW, vidH, useCrop, cropRect);
                  if useDxgi then
                    dxgi.SeedInitialFrame(rawFrame);
                end;

                if not pipeStarted then
                begin
                  cmd := BuildFfmpegCommand(vidW, vidH, fps, targetFile);
                  if not StartFfmpegPipeProcess(cmd, ProcInfo, hStdInWrite) then
                    raise Exception.Create('ffmpegの起動に失敗しました。PATH設定を確認してください。');

                  pipeStarted := True;

                  writerTask := TTask.Run(
                    procedure
                    var
                      buf: TBytes;
                    begin
                      while queue.PopItem(buf) = TWaitResult.wrSignaled do
                      begin
                        if Length(buf) = 0 then
                          Break;

                        writeOk := WriteAllToPipe(hStdInWrite, buf);
                        if not writeOk then
                          Break;
                      end;
                      if hStdInWrite <> 0 then
                      begin
                        CloseHandle(hStdInWrite);
                        hStdInWrite := 0;
                      end;
                    end);
                end;

                if queue.PushItem(rawFrame) <> TWaitResult.wrSignaled then
                begin
                  canceled := True;
                  Break;
                end;

                if i < totalFrames then
                begin
                  nextFrameTimeMs := i * frameIntervalMs;
                  remainMs := nextFrameTimeMs - sw.Elapsed.TotalMilliseconds;
                  if remainMs > 1.0 then
                  begin
                    if FCancelEvent.WaitFor(Trunc(remainMs)) = wrSignaled then
                    begin
                      canceled := True;
                      Break;
                    end;
                  end;
                end;
              end;

              if pipeStarted then
              begin
                queue.PushItem(nil);
                writerTask.Wait;
              end;
            finally
              dxgi.Free;
            end;
          finally
            queue.Free;
          end;
        end;
      except
        on E: Exception do
        begin
          errorMsg := E.Message;
          canceled := True;
        end;
      end;

      // 3. 後処理（ffmpegプロセス終了待機とUI復帰）
      TThread.Queue(nil,
        procedure
        begin
          if WindowState = TWindowState.wsMinimized then
            WindowState := TWindowState.wsNormal;
          if canceled then
            Caption := Format(title, ['[中断]'])
          else
            Caption := Format(title, ['[仕上げ中]']);
        end);

      if pipeStarted then
      begin
        WaitForSingleObject(ProcInfo.hProcess, INFINITE);
        CloseHandle(ProcInfo.hProcess);
        CloseHandle(ProcInfo.hThread);
      end;

      if canceled then
      begin
        if FileExists(targetFile) then
          DeleteFile(targetFile);
      end;

      TThread.Queue(nil,
        procedure
        begin
          FTask := nil;
          SetRunningUI(False, '');
          if errorMsg <> '' then
            Application.MessageBox(PChar(errorMsg), 'エラー', MB_ICONERROR or MB_OK)
          else if not canceled then
            ShowMessage(Format('完成 (キャプチャ: %s / エンコーダ: %s)',
              [if useDxgi then 'DXGI' else 'GDI', CachedEncoder]));
        end);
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

procedure TForm1.CaptureScreenToRawBgraGdi(out RawBgra: TBytes; out OutWidth, OutHeight: Integer;
  UseCrop: Boolean; const CropRect: TRect);
var
  DesktopDC, MemDC: HDC;
  DesktopHandle: HWND;
  ScreenRect, TargetRect: TRect;
  BmpInfo: TBitmapInfo;
  DibBmp: HBITMAP;
  OldObj: HGDIOBJ;
  BitsPtr: Pointer;
  RowBytes: Integer;
begin
  DesktopHandle := GetDesktopWindow;
  DesktopDC := GetDC(DesktopHandle);
  try
    GetWindowRect(DesktopHandle, ScreenRect);

    if UseCrop then
    begin
      TargetRect := CropRect;
      TargetRect.NormalizeRect;
      TargetRect.Intersect(ScreenRect);
    end
    else
      TargetRect := ScreenRect;

    OutWidth := TargetRect.Width;
    OutHeight := TargetRect.Height;
    RowBytes := OutWidth * 4;
    SetLength(RawBgra, RowBytes * OutHeight);

    ZeroMemory(@BmpInfo, SizeOf(BmpInfo));
    BmpInfo.bmiHeader.biSize := SizeOf(TBitmapInfoHeader);
    BmpInfo.bmiHeader.biWidth := OutWidth;
    BmpInfo.bmiHeader.biHeight := -OutHeight;
    BmpInfo.bmiHeader.biPlanes := 1;
    BmpInfo.bmiHeader.biBitCount := 32;
    BmpInfo.bmiHeader.biCompression := BI_RGB;

    MemDC := CreateCompatibleDC(DesktopDC);
    try
      DibBmp := CreateDIBSection(MemDC, BmpInfo, DIB_RGB_COLORS, BitsPtr, 0, 0);
      if DibBmp <> 0 then
      try
        OldObj := SelectObject(MemDC, DibBmp);
        try
          BitBlt(MemDC, 0, 0, OutWidth, OutHeight, DesktopDC, TargetRect.Left, TargetRect.Top, SRCCOPY);
          Move(BitsPtr^, RawBgra[0], RowBytes * OutHeight);
        finally
          SelectObject(MemDC, OldObj);
        end;
      finally
        DeleteObject(DibBmp);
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
  if Assigned(FTask) then
  begin
    CanClose := False;
    CancelCapture;
  end;
end;

end.
