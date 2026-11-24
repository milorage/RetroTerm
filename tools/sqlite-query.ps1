# Tiny SQLite runner over Windows' built-in winsqlite3.dll.  sq.ps1 <db> <sql> [-Write]
param([string]$Db, [string]$Sql, [switch]$Write)
Add-Type @'
using System; using System.Runtime.InteropServices; using System.Collections.Generic; using System.Text;
public static class Sq {
  [DllImport("winsqlite3.dll")] static extern int sqlite3_open_v2(byte[] f, out IntPtr db, int flags, IntPtr vfs);
  [DllImport("winsqlite3.dll")] static extern int sqlite3_prepare_v2(IntPtr db, byte[] sql, int n, out IntPtr st, IntPtr tail);
  [DllImport("winsqlite3.dll")] static extern int sqlite3_step(IntPtr st);
  [DllImport("winsqlite3.dll")] static extern int sqlite3_column_count(IntPtr st);
  [DllImport("winsqlite3.dll")] static extern int sqlite3_column_type(IntPtr st, int i);
  [DllImport("winsqlite3.dll")] static extern IntPtr sqlite3_column_text(IntPtr st, int i);
  [DllImport("winsqlite3.dll")] static extern IntPtr sqlite3_column_blob(IntPtr st, int i);
  [DllImport("winsqlite3.dll")] static extern int sqlite3_column_bytes(IntPtr st, int i);
  [DllImport("winsqlite3.dll")] static extern int sqlite3_finalize(IntPtr st);
  [DllImport("winsqlite3.dll")] static extern int sqlite3_close(IntPtr db);
  [DllImport("winsqlite3.dll")] static extern IntPtr sqlite3_errmsg(IntPtr db);
  static byte[] U(string s){ return Encoding.UTF8.GetBytes(s+"\0"); }
  public static List<string> Q(string file, string sql, bool write){
    var r=new List<string>(); IntPtr db; sqlite3_open_v2(U(file), out db, write ? 2 : 1, IntPtr.Zero); IntPtr st;
    if (sqlite3_prepare_v2(db, U(sql), -1, out st, IntPtr.Zero)!=0) { r.Add("ERROR " + Marshal.PtrToStringAnsi(sqlite3_errmsg(db))); sqlite3_close(db); return r; }
    int rc;
    while ((rc = sqlite3_step(st))==100) { var sb=new StringBuilder(); for(int i=0;i<sqlite3_column_count(st);i++){ if(i>0) sb.Append(" | ");
      if (sqlite3_column_type(st,i)==4) { int n=sqlite3_column_bytes(st,i); var b=new byte[n]; if(n>0) Marshal.Copy(sqlite3_column_blob(st,i),b,0,n); sb.Append("blob["+n+"] "+BitConverter.ToString(b).Replace("-","")); }
      else { IntPtr p=sqlite3_column_text(st,i); sb.Append(p==IntPtr.Zero?"NULL":Marshal.PtrToStringAnsi(p)); } } r.Add(sb.ToString()); }
    if (rc != 101) r.Add("ERROR " + Marshal.PtrToStringAnsi(sqlite3_errmsg(db)));
    sqlite3_finalize(st); sqlite3_close(db); return r; }
}
'@
[Sq]::Q($Db, $Sql, [bool]$Write)
