<#
  Keychron 電池報告 (0xA4) の確認スクリプト
  ------------------------------------------
  Windows に最初から入っている PowerShell だけで動きます（ほかのアプリは不要）。

  使い方（PowerShell を開いて、このファイルのあるフォルダで）:
      powershell -ExecutionPolicy Bypass -File .\kc_battery_check.ps1
      powershell -ExecutionPolicy Bypass -File .\kc_battery_check.ps1 -Seconds 60

  していること:
    - 2.4GHz の受信機 (Keychron Link: VID 0x3434 / PID 0xD030) の raw HID
      (usage page 0xFF60 / usage 0x61) を読み取り専用で開き、届いた 0xA4 の報告を表示します。
    - どの機器にも何も送りません（受け取るだけ）。
      キーボードが約2秒ごとに自分から送ってくる報告が表示されれば成功です。

  報告の形 (raw HID 32バイトの先頭):
    [0] 0xA4  [1] 残量 %  [2] 電圧 mV 下位  [3] 電圧 mV 上位
    [4] 充電 (0=電池で動作 / 1=充電中 / 2=満充電)
    [5] つなぎ方 (0x01=ケーブル / 0x02=Bluetooth / 0x04=2.4GHz)
    [6] 機種 id (1=K10 HE, 2=Q1 HE, 3=K4 Max, 4=Q0 Max, 0=不明)
#>
param(
    [int]$Seconds = 30
)

$source = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using Microsoft.Win32.SafeHandles;

public static class KcBatteryCheck
{
    const ushort VID = 0x3434;
    const ushort LINK_PID = 0xD030;
    const ushort RAW_USAGE_PAGE = 0xFF60;
    const ushort RAW_USAGE = 0x61;
    const byte KC_GET_BATTERY = 0xA4;

    static readonly Dictionary<int, string> ModelNames = new Dictionary<int, string> {
        { 1, "K10 HE" }, { 2, "Q1 HE" }, { 3, "K4 Max" }, { 4, "Q0 Max" },
    };

    [StructLayout(LayoutKind.Sequential)]
    struct SP_DEVICE_INTERFACE_DATA { public int cbSize; public Guid InterfaceClassGuid; public int Flags; public IntPtr Reserved; }

    [StructLayout(LayoutKind.Sequential)]
    struct HIDD_ATTRIBUTES { public int Size; public ushort VendorID; public ushort ProductID; public ushort VersionNumber; }

    [StructLayout(LayoutKind.Sequential)]
    struct HIDP_CAPS {
        public ushort Usage; public ushort UsagePage;
        public ushort InputReportByteLength; public ushort OutputReportByteLength; public ushort FeatureReportByteLength;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 17)] public ushort[] Reserved;
        public ushort NumberLinkCollectionNodes;
        public ushort NumberInputButtonCaps; public ushort NumberInputValueCaps; public ushort NumberInputDataIndices;
        public ushort NumberOutputButtonCaps; public ushort NumberOutputValueCaps; public ushort NumberOutputDataIndices;
        public ushort NumberFeatureButtonCaps; public ushort NumberFeatureValueCaps; public ushort NumberFeatureDataIndices;
    }

    [DllImport("hid.dll")] static extern void HidD_GetHidGuid(out Guid guid);
    [DllImport("hid.dll", SetLastError = true)] static extern bool HidD_GetAttributes(SafeFileHandle h, ref HIDD_ATTRIBUTES a);
    [DllImport("hid.dll", SetLastError = true)] static extern bool HidD_GetPreparsedData(SafeFileHandle h, out IntPtr p);
    [DllImport("hid.dll")] static extern bool HidD_FreePreparsedData(IntPtr p);
    [DllImport("hid.dll")] static extern int HidP_GetCaps(IntPtr p, out HIDP_CAPS caps);

    [DllImport("setupapi.dll", SetLastError = true)]
    static extern IntPtr SetupDiGetClassDevs(ref Guid g, IntPtr enumerator, IntPtr parent, int flags);
    [DllImport("setupapi.dll", SetLastError = true)]
    static extern bool SetupDiEnumDeviceInterfaces(IntPtr set, IntPtr info, ref Guid g, int index, ref SP_DEVICE_INTERFACE_DATA d);
    [DllImport("setupapi.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool SetupDiGetDeviceInterfaceDetail(IntPtr set, ref SP_DEVICE_INTERFACE_DATA d, IntPtr detail, int size, out int required, IntPtr info);
    [DllImport("setupapi.dll")] static extern bool SetupDiDestroyDeviceInfoList(IntPtr set);

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr sec, uint disposition, uint flags, IntPtr template);

    const uint GENERIC_READ = 0x80000000;
    const uint FILE_SHARE_READ = 1, FILE_SHARE_WRITE = 2, OPEN_EXISTING = 3;
    const int DIGCF_PRESENT = 0x2, DIGCF_DEVICEINTERFACE = 0x10;

    static readonly object ConsoleLock = new object();
    static int reportCount = 0;

    class RawDevice {
        public string Path; public int InLen; public string Label; public FileStream Stream;
    }

    static List<string> HidPaths() {
        List<string> paths = new List<string>();
        Guid g; HidD_GetHidGuid(out g);
        IntPtr set = SetupDiGetClassDevs(ref g, IntPtr.Zero, IntPtr.Zero, DIGCF_PRESENT | DIGCF_DEVICEINTERFACE);
        if (set == IntPtr.Zero || set == new IntPtr(-1)) return paths;
        try {
            for (int i = 0; ; i++) {
                SP_DEVICE_INTERFACE_DATA d = new SP_DEVICE_INTERFACE_DATA();
                d.cbSize = Marshal.SizeOf(typeof(SP_DEVICE_INTERFACE_DATA));
                if (!SetupDiEnumDeviceInterfaces(set, IntPtr.Zero, ref g, i, ref d)) break;
                int required;
                SetupDiGetDeviceInterfaceDetail(set, ref d, IntPtr.Zero, 0, out required, IntPtr.Zero);
                if (required <= 0) continue;
                IntPtr buf = Marshal.AllocHGlobal(required);
                try {
                    Marshal.WriteInt32(buf, IntPtr.Size == 8 ? 8 : 6);
                    if (SetupDiGetDeviceInterfaceDetail(set, ref d, buf, required, out required, IntPtr.Zero)) {
                        paths.Add(Marshal.PtrToStringUni(new IntPtr(buf.ToInt64() + 4)));
                    }
                } finally { Marshal.FreeHGlobal(buf); }
            }
        } finally { SetupDiDestroyDeviceInfoList(set); }
        return paths;
    }

    static List<RawDevice> FindDevices() {
        List<RawDevice> list = new List<RawDevice>();
        foreach (string path in HidPaths()) {
            using (SafeFileHandle h = CreateFile(path, 0, FILE_SHARE_READ | FILE_SHARE_WRITE, IntPtr.Zero, OPEN_EXISTING, 0, IntPtr.Zero)) {
                if (h.IsInvalid) continue;
                HIDD_ATTRIBUTES a = new HIDD_ATTRIBUTES();
                a.Size = Marshal.SizeOf(typeof(HIDD_ATTRIBUTES));
                if (!HidD_GetAttributes(h, ref a) || a.VendorID != VID || a.ProductID != LINK_PID) continue;
                IntPtr pp;
                if (!HidD_GetPreparsedData(h, out pp)) continue;
                HIDP_CAPS caps;
                HidP_GetCaps(pp, out caps);
                HidD_FreePreparsedData(pp);
                if (caps.UsagePage != RAW_USAGE_PAGE || caps.Usage != RAW_USAGE) continue;
                RawDevice dev = new RawDevice();
                dev.Path = path;
                dev.InLen = caps.InputReportByteLength;
                dev.Label = "Keychron Link (2.4GHz 受信機)";
                list.Add(dev);
            }
        }
        return list;
    }

    static void Log(string s) {
        lock (ConsoleLock) { Console.WriteLine(DateTime.Now.ToString("HH:mm:ss") + "  " + s); }
    }

    static string ChargingText(int c) {
        if (c == 0) return "電池で動作";
        if (c == 1) return "充電中";
        if (c == 2) return "満充電";
        return "? (" + c + ")";
    }

    static string TransportText(int t) {
        if (t == 0x01) return "ケーブル";
        if (t == 0x02) return "Bluetooth";
        if (t == 0x04) return "2.4GHz";
        return string.Format("? (0x{0:X2})", t);
    }

    static void Reader(object o) {
        RawDevice dev = (RawDevice)o;
        byte[] buf = new byte[dev.InLen];
        while (true) {
            int n;
            try { n = dev.Stream.Read(buf, 0, buf.Length); } catch (Exception) { return; }
            if (n <= 1) continue;
            // buf[0] is the HID report id (0); the QMK raw HID payload starts at buf[1].
            if (buf[1] != KC_GET_BATTERY) continue;
            int pct = buf[2];
            int mv = buf[3] | (buf[4] << 8);
            int chg = buf[5];
            int tr = buf[6];
            int model = n > 7 ? buf[7] : 0;
            string modelName;
            if (!ModelNames.TryGetValue(model, out modelName)) modelName = "不明";
            Interlocked.Increment(ref reportCount);
            Log(string.Format("{0}: 残量 {1}%  電圧 {2} mV  {3}  つなぎ方 {4}  機種 id {5} ({6})",
                dev.Label, pct, mv, ChargingText(chg), TransportText(tr), model, modelName));
        }
    }

    public static int Run(int seconds) {
        List<RawDevice> devices = FindDevices();
        if (devices.Count == 0) {
            Console.WriteLine("Keychron Link (受信機) の raw HID (0xFF60) が見つかりません。受信機を挿しているか確かめてください。");
            return 1;
        }
        List<RawDevice> opened = new List<RawDevice>();
        foreach (RawDevice dev in devices) {
            // Read-only handle; reading blocks on its own thread.
            SafeFileHandle h = CreateFile(dev.Path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                          IntPtr.Zero, OPEN_EXISTING, 0, IntPtr.Zero);
            if (h.IsInvalid) {
                Console.WriteLine("開けませんでした: " + dev.Label + " (エラー " + Marshal.GetLastWin32Error() + ")");
                continue;
            }
            dev.Stream = new FileStream(h, FileAccess.Read, 1, false);
            opened.Add(dev);
            Console.WriteLine("聞いています: " + dev.Label);
            Thread t = new Thread(Reader);
            t.IsBackground = true;
            t.Start(dev);
        }
        if (opened.Count == 0) return 1;
        Console.WriteLine(seconds + " 秒のあいだ待ちます（2.4GHz ならキーボードから約2秒ごとに届くはずです）...");
        Console.WriteLine();

        DateTime end = DateTime.Now.AddSeconds(seconds);
        while (DateTime.Now < end) {
            Thread.Sleep(200);
        }

        Console.WriteLine();
        if (reportCount > 0) {
            Console.WriteLine("OK: 0xA4 の報告を " + reportCount + " 回受け取りました。");
            return 0;
        }
        Console.WriteLine("0xA4 の報告は届きませんでした。");
        Console.WriteLine("  - キーボードの切り替えスイッチが 2.4GHz になっていて、受信機とつながっているか");
        Console.WriteLine("  - 電池報告つきのファームウェアが書き込まれているか");
        Console.WriteLine("  - キーボードが眠っていないか（キーを1つ押してから試す）");
        return 2;
    }
}
'@

Add-Type -TypeDefinition $source -Language CSharp
$code = [KcBatteryCheck]::Run($Seconds)
exit $code
