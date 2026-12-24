# NSMW External OS SendInput Helper (Windows PowerShell 5.1, zero dependencies)
# Usage: powershell -ExecutionPolicy Bypass -File tools\os_input_helper.ps1
param(
    [int]$Port = 28465
)

$code = @'
using System;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

public static class NsmwOsInput
{
    [StructLayout(LayoutKind.Sequential)]
    public struct INPUT
    {
        public uint type;
        public InputUnion U;
    }

    [StructLayout(LayoutKind.Explicit)]
    public struct InputUnion
    {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct MOUSEINPUT
    {
        public int dx;
        public int dy;
        public uint mouseData;
        public uint dwFlags;
        public uint time;
        public IntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct KEYBDINPUT
    {
        public ushort wVk;
        public ushort wScan;
        public uint dwFlags;
        public uint time;
        public IntPtr dwExtraInfo;
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

    [DllImport("user32.dll")]
    private static extern uint MapVirtualKey(uint uCode, uint uMapType);

    private const uint INPUT_MOUSE = 0;
    private const uint INPUT_KEYBOARD = 1;
    private const uint KEYEVENTF_KEYUP = 0x0002;
    private const uint KEYEVENTF_SCANCODE = 0x0008;
    private const uint MOUSEEVENTF_LEFTDOWN = 0x0002;
    private const uint MOUSEEVENTF_LEFTUP = 0x0004;

    public static void KeyEvent(uint vk, bool down)
    {
        ushort scan = (ushort)MapVirtualKey(vk, 0);
        var inp = new INPUT
        {
            type = INPUT_KEYBOARD,
            U = new InputUnion
            {
                ki = new KEYBDINPUT
                {
                    wVk = 0,
                    wScan = scan,
                    dwFlags = KEYEVENTF_SCANCODE | (down ? 0u : KEYEVENTF_KEYUP),
                    time = 0,
                    dwExtraInfo = IntPtr.Zero
                }
            }
        };
        SendInput(1, new[] { inp }, Marshal.SizeOf(typeof(INPUT)));
    }

    public static void MouseLeft(bool down)
    {
        var inp = new INPUT
        {
            type = INPUT_MOUSE,
            U = new InputUnion
            {
                mi = new MOUSEINPUT
                {
                    dx = 0,
                    dy = 0,
                    mouseData = 0,
                    dwFlags = down ? MOUSEEVENTF_LEFTDOWN : MOUSEEVENTF_LEFTUP,
                    time = 0,
                    dwExtraInfo = IntPtr.Zero
                }
            }
        };
        SendInput(1, new[] { inp }, Marshal.SizeOf(typeof(INPUT)));
    }

    public static void TapKey(uint vk, int holdMs)
    {
        KeyEvent(vk, true);
        Task.Run(() =>
        {
            Thread.Sleep(Math.Max(1, Math.Min(holdMs, 500)));
            KeyEvent(vk, false);
        });
    }

    public static void TapMouseLeft(int holdMs)
    {
        MouseLeft(true);
        Task.Run(() =>
        {
            Thread.Sleep(Math.Max(1, Math.Min(holdMs, 500)));
            MouseLeft(false);
        });
    }

    private static void HandleCommand(string msg)
    {
        if (string.IsNullOrEmpty(msg)) return;
        string[] parts = msg.Split(':');
        string op = parts[0];
        if (op == "tap" && parts.Length >= 3)
        {
            uint vk = Convert.ToUInt32(parts[1], 16);
            int holdMs = int.Parse(parts[2]);
            TapKey(vk, holdMs);
        }
        else if (op == "m1tap" && parts.Length >= 2)
        {
            int holdMs = int.Parse(parts[1]);
            TapMouseLeft(holdMs);
        }
        else if (op == "kd" && parts.Length >= 2)
        {
            KeyEvent(Convert.ToUInt32(parts[1], 16), true);
        }
        else if (op == "ku" && parts.Length >= 2)
        {
            KeyEvent(Convert.ToUInt32(parts[1], 16), false);
        }
        else if (op == "m1d")
        {
            MouseLeft(true);
        }
        else if (op == "m1u")
        {
            MouseLeft(false);
        }
    }

    private static int ReadExact(NetworkStream stream, byte[] buf, int count)
    {
        int offset = 0;
        while (offset < count)
        {
            int n = stream.Read(buf, offset, count - offset);
            if (n <= 0) return -1;
            offset += n;
        }
        return offset;
    }

    private static void HandleClient(TcpClient client)
    {
        try
        {
            client.NoDelay = true;
            using (var stream = client.GetStream())
            {
                var reader = new StreamReader(stream, Encoding.ASCII, false, 1024, true);
                string line;
                string wsKey = null;
                while (!string.IsNullOrEmpty(line = reader.ReadLine()))
                {
                    if (line.StartsWith("Sec-WebSocket-Key:", StringComparison.OrdinalIgnoreCase))
                    {
                        wsKey = line.Substring(18).Trim();
                    }
                }
                if (wsKey == null) return;

                string accept;
                using (var sha1 = SHA1.Create())
                {
                    byte[] hash = sha1.ComputeHash(Encoding.ASCII.GetBytes(wsKey + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"));
                    accept = Convert.ToBase64String(hash);
                }

                string resp =
                    "HTTP/1.1 101 Switching Protocols\r\n" +
                    "Connection: Upgrade\r\n" +
                    "Upgrade: websocket\r\n" +
                    "Sec-WebSocket-Accept: " + accept + "\r\n\r\n";
                byte[] respBytes = Encoding.ASCII.GetBytes(resp);
                stream.Write(respBytes, 0, respBytes.Length);

                byte[] hdr = new byte[2];
                while (ReadExact(stream, hdr, 2) == 2)
                {
                    int opcode = hdr[0] & 0x0F;
                    bool masked = (hdr[1] & 0x80) != 0;
                    long len = hdr[1] & 0x7F;
                    if (len == 126)
                    {
                        byte[] ext = new byte[2];
                        if (ReadExact(stream, ext, 2) != 2) break;
                        len = (ext[0] << 8) | ext[1];
                    }
                    else if (len == 127)
                    {
                        break;
                    }
                    byte[] mask = new byte[4];
                    if (masked && ReadExact(stream, mask, 4) != 4) break;

                    byte[] payload = new byte[len];
                    if (len > 0 && ReadExact(stream, payload, (int)len) != (int)len) break;
                    if (masked)
                    {
                        for (int i = 0; i < payload.Length; i++)
                            payload[i] = (byte)(payload[i] ^ mask[i % 4]);
                    }

                    if (opcode == 8) break;
                    if (opcode == 9)
                    {
                        byte[] pong = new byte[2 + payload.Length];
                        pong[0] = 0x8A;
                        pong[1] = (byte)payload.Length;
                        Buffer.BlockCopy(payload, 0, pong, 2, payload.Length);
                        stream.Write(pong, 0, pong.Length);
                        continue;
                    }
                    if (opcode == 1)
                    {
                        HandleCommand(Encoding.UTF8.GetString(payload));
                    }
                }
            }
        }
        catch { }
        finally
        {
            try { client.Close(); } catch { }
        }
    }

    public static void Serve(int port)
    {
        var listener = new TcpListener(IPAddress.Loopback, port);
        listener.Start();
        Console.WriteLine("[nsmw-os-input] listening on ws://127.0.0.1:" + port);
        while (true)
        {
            var client = listener.AcceptTcpClient();
            Task.Run(() => HandleClient(client));
        }
    }
}
'@

Add-Type -TypeDefinition $code -Language CSharp
[NsmwOsInput]::Serve($Port)
