use std::{
    env,
    fs::{File, OpenOptions},
    io::{self, Read, Write},
    os::windows::io::FromRawHandle,
};
use windows_sys::Win32::{Foundation::INVALID_HANDLE_VALUE, System::Mailslots::CreateMailslotW};
fn address() -> String {
    format!(
        r"\\.\mailslot\AgentMascot-{}",
        env::var("USERNAME").unwrap_or_default()
    )
}
pub struct Inbox(File);
impl Inbox {
    fn create(name: &str) -> io::Result<Self> {
        let wide: Vec<_> = name.encode_utf16().chain(Some(0)).collect();
        // Zero timeout keeps the monitor nonblocking. File owns the returned handle.
        let h = unsafe { CreateMailslotW(wide.as_ptr(), 8192, 0, std::ptr::null()) };
        if h == INVALID_HANDLE_VALUE {
            return Err(io::Error::last_os_error());
        }
        Ok(Self(unsafe { File::from_raw_handle(h) }))
    }
    pub fn recv(&self, buf: &mut [u8]) -> io::Result<usize> {
        (&self.0).read(buf)
    }
}
pub fn listen() -> Option<Inbox> {
    Inbox::create(&address()).ok()
}
fn writer(name: &str) -> io::Result<File> {
    OpenOptions::new().write(true).open(name)
}
pub fn send(bytes: &[u8]) -> io::Result<()> {
    writer(&address())?.write_all(bytes)
}
#[cfg(test)]
pub fn pair() -> (File, Inbox) {
    let name = format!("{}-{}", address(), crate::id());
    let listener = Inbox::create(&name).unwrap();
    (writer(&name).unwrap(), listener)
}
