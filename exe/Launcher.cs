// DMBTC Device Deployment Script: exe wrapper.
//
// The exe carries WindowsOSDeviceDeployment.ps1 inside it. When run, it
// writes the script to a temporary folder, runs it in this console window
// with PowerShell 7 (or Windows PowerShell 5.1, which relaunches it in 7),
// and deletes the temporary copy when the script ends.
//
// Build with Build-Exe.ps1 (in the repository root). Rebuild after every
// change to the script: the exe holds a copy, not a link.
//
// Keep to C# 5 syntax: it is compiled by the csc.exe that ships with Windows.

using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;

[assembly: AssemblyTitle("DMBTC Device Deployment Script")]
[assembly: AssemblyProduct("DMBTC Device Deployment Script")]
[assembly: AssemblyCompany("Warrington College of Business, University of Florida")]
[assembly: AssemblyDescription("Runs the DMBTC Windows device deployment script.")]

static class Program
{
    const string ScriptName = "WindowsOSDeviceDeployment.ps1";

    static int Main()
    {
        Console.Title = "DMBTC Device Deployment Script";

        string folder = Path.Combine(Path.GetTempPath(), "DMBTC-" + Guid.NewGuid().ToString("N"));
        string script = Path.Combine(folder, ScriptName);

        try
        {
            Directory.CreateDirectory(folder);
            using (Stream source = Assembly.GetExecutingAssembly().GetManifestResourceStream(ScriptName))
            using (FileStream target = File.Create(script))
            {
                if (source == null) throw new InvalidOperationException("The script is missing from this exe. Rebuild it with Build-Exe.ps1.");
                source.CopyTo(target);
            }

            ProcessStartInfo start = new ProcessStartInfo(FindPowerShell(),
                "-NoProfile -ExecutionPolicy Bypass -File \"" + script + "\"");
            start.UseShellExecute = false;   // run in this console window

            using (Process process = Process.Start(start))
            {
                process.WaitForExit();
                return process.ExitCode;
            }
        }
        catch (Exception e)
        {
            Console.ForegroundColor = ConsoleColor.Red;
            Console.WriteLine("Could not start the deployment script: " + e.Message);
            Console.ResetColor();
            Console.Write("Press Enter to close this window");
            Console.ReadLine();
            return 1;
        }
        finally
        {
            try { Directory.Delete(folder, true); } catch { }
        }
    }

    // PowerShell 7 if installed; otherwise Windows PowerShell 5.1, where the
    // script itself explains that PowerShell 7 is required.
    static string FindPowerShell()
    {
        string pwsh = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"PowerShell\7\pwsh.exe");
        if (File.Exists(pwsh)) return pwsh;

        string path = Environment.GetEnvironmentVariable("PATH") ?? "";
        foreach (string dir in path.Split(';'))
        {
            try
            {
                string candidate = Path.Combine(dir.Trim(), "pwsh.exe");
                if (dir.Trim().Length > 0 && File.Exists(candidate)) return candidate;
            }
            catch (ArgumentException) { }
        }

        return Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
    }
}
