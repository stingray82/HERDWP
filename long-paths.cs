// Windows extended-length paths, independent of PowerShell 5.1's filesystem provider.
using System;
using System.IO;
using System.IO.Compression;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
using System.Security.Cryptography;

public static class HerdWPFiles {
    const uint DirectoryFlag=16, Reparse=1024, ReadOnly=1, Invalid=0xffffffff;
    [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
    struct FindData {
        public uint Attributes;
        public System.Runtime.InteropServices.ComTypes.FILETIME Creation, Access, Write;
        public uint SizeHigh, SizeLow, Reserved0, Reserved1;
        [MarshalAs(UnmanagedType.ByValTStr,SizeConst=260)] public string Name;
        [MarshalAs(UnmanagedType.ByValTStr,SizeConst=14)] public string Alternate;
    }
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,ExactSpelling=true)] static extern uint GetFileAttributesW(string p);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,ExactSpelling=true)] static extern bool SetFileAttributesW(string p,uint a);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,ExactSpelling=true)] static extern IntPtr FindFirstFileW(string p,out FindData d);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,ExactSpelling=true)] static extern bool FindNextFileW(IntPtr h,out FindData d);
    [DllImport("kernel32.dll",SetLastError=true)] static extern bool FindClose(IntPtr h);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,ExactSpelling=true)] static extern bool CreateDirectoryW(string p,IntPtr security);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,ExactSpelling=true)] static extern bool CopyFileW(string src,string dst,bool failIfExists);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,ExactSpelling=true)] static extern bool DeleteFileW(string p);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,ExactSpelling=true)] static extern bool RemoveDirectoryW(string p);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true,ExactSpelling=true)] static extern SafeFileHandle CreateFileW(string p,uint access,uint share,IntPtr security,uint disposition,uint flags,IntPtr template);
    public sealed class Entry { public string Relative; public string FullName; public string Name; public bool IsDirectory; public long Length; }
    static Exception Fail(string p,int code) { return new IOException(p+": "+new Win32Exception(code).Message); }
    static string Canonical(string p) {
        // Only accept conventional, absolute local paths; deep descendants are assembled internally.
        if (String.IsNullOrEmpty(p) || p.Length<3 || p[1]!=':' || (p[2]!='\\' && p[2]!='/')) throw new IOException("Absolute local drive path required: "+p);
        p=p.Replace('/','\\');
        string[] parts=p.Substring(3).Split(new[]{'\\'},StringSplitOptions.RemoveEmptyEntries);
        var clean=new List<string>(); foreach(string part in parts) { if(part==".") continue; ValidatePart(part); clean.Add(part); }
        return p.Substring(0,3)+String.Join("\\",clean.ToArray());
    }
    static void ValidatePart(string s) {
        if (s.Length==0 || s=="." || s==".." || s.EndsWith(".") || s.EndsWith(" ") || s.IndexOfAny(new[]{':','*','?','"','<','>','|','\0','/','\\'})>=0) throw new IOException("Unsafe path component: "+s);
        foreach(char c in s) if(c<32) throw new IOException("Invalid path character");
        string stem=s.Split('.')[0].ToUpperInvariant();
        if(stem=="CON"||stem=="PRN"||stem=="AUX"||stem=="NUL"||System.Text.RegularExpressions.Regex.IsMatch(stem,@"^(COM|LPT)[1-9¹²³]$")) throw new IOException("Reserved path component: "+s);
    }
    static string X(string p) { return @"\\?\"+p; }
    static string Child(string p,string rel) { return p.TrimEnd('\\')+"\\"+rel; }
    static uint Attr(string p) { uint a=GetFileAttributesW(X(p)); if(a==Invalid) throw Fail(p,Marshal.GetLastWin32Error()); if((a&Reparse)!=0) throw new IOException("Reparse point refused: "+p); return a; }
    static void Ancestors(string p) { string q=p; while(q.Length>3) { int at=q.LastIndexOf('\\'); q=at==2?q.Substring(0,3):q.Substring(0,at); if((Attr(q)&DirectoryFlag)==0) throw new IOException("Not a directory: "+q); } }
    static void Walk(string p,string rel,List<Entry> list) {
        Attr(p); FindData d; IntPtr h=FindFirstFileW(X(Child(p,"*")),out d);
        if(h==new IntPtr(-1)) { int code=Marshal.GetLastWin32Error(); if(code==2 || code==18) return; throw Fail(p,code); }
        try { do {
            if(d.Name=="."||d.Name=="..") continue;
            string full=Child(p,d.Name); if((d.Attributes&Reparse)!=0) throw new IOException("Reparse point refused: "+full);
            ValidatePart(d.Name); string r=rel.Length==0?d.Name:rel+"\\"+d.Name;
            bool dir=(d.Attributes&DirectoryFlag)!=0;
            list.Add(new Entry{Relative=r,FullName=full,Name=d.Name,IsDirectory=dir,Length=dir?0:((long)d.SizeHigh<<32)|d.SizeLow});
            if(dir) Walk(full,r,list);
        } while(FindNextFileW(h,out d)); int err=Marshal.GetLastWin32Error(); if(err!=18) throw Fail(p,err); }
        finally { FindClose(h); }
    }
    public static Entry[] Scan(string path) { string p=Canonical(path); Ancestors(p); uint a=Attr(p); var l=new List<Entry>(); if((a&DirectoryFlag)!=0) Walk(p,"",l); return l.ToArray(); }
    static void MakeDir(string p) {
        if(p.Length==3) { Attr(p); return; }
        int i=p.LastIndexOf('\\'); string parent=i==2?p.Substring(0,3):p.Substring(0,i);
        MakeDir(parent);
        if(!CreateDirectoryW(X(p),IntPtr.Zero)) { int code=Marshal.GetLastWin32Error(); if(code!=183 || (Attr(p)&DirectoryFlag)==0) throw Fail(p,code); }
        Attr(p);
    }
    public static void EnsureDirectory(string path) { MakeDir(Canonical(path)); }
    static FileStream Open(string p,bool write) {
        SafeFileHandle h=CreateFileW(X(p),write?0x40000000u:0x80000000u,write?0u:1u,IntPtr.Zero,write?1u:3u,128,IntPtr.Zero);
        if(h.IsInvalid) { int err=Marshal.GetLastWin32Error(); h.Dispose(); throw Fail(p,err); }
        try { return new FileStream(h,write?FileAccess.Write:FileAccess.Read); } catch { h.Dispose(); throw; }
    }
    public static void WriteNewText(string path,string text) { string p=Canonical(path); Ancestors(p); using(var s=Open(p,true)) using(var w=new StreamWriter(s,new System.Text.UTF8Encoding(false))) w.Write(text); }
    public static string ReadText(string path) { string p=Canonical(path); Ancestors(p); Attr(p); using(var s=Open(p,false)) using(var r=new StreamReader(s)) return r.ReadToEnd(); }
    public static string HashFile(string path) { string p=Canonical(path); Ancestors(p); Attr(p); using(var s=Open(p,false)) return Hash(s); }
    static string Hash(Stream s) { using(var sha=SHA256.Create()) return BitConverter.ToString(sha.ComputeHash(s)); }
    static bool Skip(Entry e,bool skipLogin) { string first=e.Relative.Split('\\')[0]; return skipLogin && first.StartsWith("herdwp-login-",StringComparison.OrdinalIgnoreCase); }
    public static void CopyTree(string source,string target,bool skipLogin) {
        string src=Canonical(source), dst=Canonical(target);
        if(src.Equals(dst,StringComparison.OrdinalIgnoreCase)||src.StartsWith(dst.TrimEnd('\\')+"\\",StringComparison.OrdinalIgnoreCase)||dst.StartsWith(src.TrimEnd('\\')+"\\",StringComparison.OrdinalIgnoreCase)) throw new IOException("Copy paths overlap");
        Entry[] entries=Scan(src); if((Attr(src)&DirectoryFlag)==0) throw new IOException("Copy source must be a directory");
        MakeDir(dst); if(Scan(dst).Length!=0) throw new IOException("Copy destination is not empty: "+dst);
        var expected=new Dictionary<string,Entry>(StringComparer.OrdinalIgnoreCase);
        foreach(Entry e in entries) { if(Skip(e,skipLogin)) continue; expected.Add(e.Relative,e); string p=Child(dst,e.Relative);
            Attr(e.FullName);
            if(e.IsDirectory) MakeDir(p); else if(!CopyFileW(X(e.FullName),X(p),true)) throw Fail(p,Marshal.GetLastWin32Error());
        }
        Entry[] actual=Scan(dst); if(actual.Length!=expected.Count) throw new IOException("Copied tree entry count mismatch");
        foreach(Entry e in actual) { Entry orig; if(!expected.TryGetValue(e.Relative,out orig)||orig.IsDirectory!=e.IsDirectory||orig.Length!=e.Length) throw new IOException("Copied tree mismatch: "+e.Relative); }
    }
    static void RemoveOne(string p,bool dir) { uint a=Attr(p); if((a&ReadOnly)!=0 && !SetFileAttributesW(X(p),(a&~ReadOnly)==0?128:(a&~ReadOnly))) throw Fail(p,Marshal.GetLastWin32Error()); if(!(dir?RemoveDirectoryW(X(p)):DeleteFileW(X(p)))) throw Fail(p,Marshal.GetLastWin32Error()); }
    public static void RemoveTree(string path) { string p=Canonical(path); if(p.Length==3) throw new IOException("Refusing drive root deletion"); Entry[] l=Scan(p); for(int i=l.Length-1;i>=0;i--) RemoveOne(l[i].FullName,l[i].IsDirectory); RemoveOne(p,(Attr(p)&DirectoryFlag)!=0); }
    public static void Compress(string source,string archive) {
        string src=Canonical(source), zip=Canonical(archive); Entry[] entries=Scan(src); Ancestors(zip);
        using(var f=Open(zip,true)) using(var z=new ZipArchive(f,ZipArchiveMode.Create)) {
            foreach(Entry e in entries) { Attr(e.FullName); var ze=z.CreateEntry(e.Relative.Replace('\\','/')+(e.IsDirectory?"/":""),CompressionLevel.Optimal); if(!e.IsDirectory) using(var a=Open(e.FullName,false)) using(var b=ze.Open()) a.CopyTo(b); }
        }
        using(var f=Open(zip,false)) using(var z=new ZipArchive(f,ZipArchiveMode.Read)) {
            if(z.Entries.Count!=entries.Length) throw new IOException("ZIP entry count mismatch");
            foreach(Entry e in entries) { var ze=z.GetEntry(e.Relative.Replace('\\','/')+(e.IsDirectory?"/":"")); if(ze==null||ze.Length!=e.Length) throw new IOException("ZIP entry mismatch: "+e.Relative); if(!e.IsDirectory) using(var a=Open(e.FullName,false)) using(var b=ze.Open()) if(Hash(a)!=Hash(b)) throw new IOException("ZIP hash mismatch: "+e.Relative); }
        }
    }
    public static void Expand(string archive,string target) {
        string zip=Canonical(archive), dst=Canonical(target); Ancestors(zip); Attr(zip); MakeDir(dst); if(Scan(dst).Length!=0) throw new IOException("ZIP destination not empty");
        var seen=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        using(var f=Open(zip,false)) using(var z=new ZipArchive(f,ZipArchiveMode.Read)) {
            foreach(var e in z.Entries) { string r=e.FullName.Replace('/','\\'); bool dir=r.EndsWith("\\"); if(dir) r=r.Substring(0,r.Length-1); foreach(string part in r.Split('\\')) ValidatePart(part); if(!seen.Add(r)) throw new IOException("Duplicate ZIP entry: "+r); string p=Child(dst,r);
                if(dir) MakeDir(p); else { int i=p.LastIndexOf('\\'); MakeDir(p.Substring(0,i)); using(var a=e.Open()) using(var b=Open(p,true)) a.CopyTo(b); }
            }
        }
        Scan(dst);
    }
}
