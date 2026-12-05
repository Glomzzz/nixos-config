//! The helper sends permissions, not events. Both clocks are CLOCK_MONOTONIC.
use std::{io, os::fd::AsRawFd};

pub const LIFETIME_NS: u64 = 100_000_000;
pub const FRAME_LEN: usize = 18;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ProfileId {
    Pass,
    Gtk,
    Micro,
}

impl ProfileId {
    pub fn from_name(name: &str) -> Self {
        match name {
            "gtk-motion-fixture" => Self::Gtk,
            "micro-motion" => Self::Micro,
            _ => Self::Pass,
        }
    }

    pub fn name(self) -> &'static str {
        match self {
            Self::Pass => "pass",
            Self::Gtk => "gtk-motion-fixture",
            Self::Micro => "micro-motion",
        }
    }
}

#[derive(Clone, Copy, Debug)]
pub struct Lease {
    pub profile: ProfileId,
    pub generation: u64,
    pub expires: u64,
}

impl Lease {
    pub fn encode(self) -> [u8; FRAME_LEN] {
        let mut frame = [0; FRAME_LEN];
        frame[0] = 1;
        frame[1] = match self.profile {
            ProfileId::Pass => 0,
            ProfileId::Gtk => 1,
            ProfileId::Micro => 2,
        };
        frame[2..10].copy_from_slice(&self.generation.to_le_bytes());
        frame[10..18].copy_from_slice(&self.expires.to_le_bytes());
        frame
    }

    pub fn decode(bytes: &[u8], now: u64, previous: Option<Self>) -> Option<Self> {
        if bytes.len() != FRAME_LEN || bytes[0] != 1 {
            return None;
        }
        let profile = match bytes[1] {
            0 => ProfileId::Pass,
            1 => ProfileId::Gtk,
            2 => ProfileId::Micro,
            _ => return None,
        };
        let generation = u64::from_le_bytes(bytes[2..10].try_into().ok()?);
        let expires = u64::from_le_bytes(bytes[10..18].try_into().ok()?);
        if generation == 0 || expires <= now || expires - now > LIFETIME_NS {
            return None;
        }
        if previous.is_some_and(|old| {
            generation < old.generation
                || (generation == old.generation
                    && (expires < old.expires || profile != old.profile))
        }) {
            return None;
        }
        Some(Self {
            profile,
            generation,
            expires,
        })
    }
}

pub fn peer_credentials(socket: &impl AsRawFd) -> io::Result<libc::ucred> {
    let mut cred = libc::ucred {
        pid: 0,
        uid: 0,
        gid: 0,
    };
    let mut len = std::mem::size_of_val(&cred) as libc::socklen_t;
    let rc = unsafe {
        libc::getsockopt(
            socket.as_raw_fd(),
            libc::SOL_SOCKET,
            libc::SO_PEERCRED,
            (&mut cred as *mut libc::ucred).cast(),
            &mut len,
        )
    };
    if rc != 0 {
        return Err(io::Error::last_os_error());
    }
    if len as usize != std::mem::size_of_val(&cred) || cred.pid <= 0 {
        return Err(io::ErrorKind::InvalidData.into());
    }
    Ok(cred)
}

pub fn monotonic_ns() -> io::Result<u64> {
    let mut time = libc::timespec {
        tv_sec: 0,
        tv_nsec: 0,
    };
    if unsafe { libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut time) } != 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(time.tv_sec as u64 * 1_000_000_000 + time.tv_nsec as u64)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn leases_are_bounded_monotonic_and_not_key_bearing() {
        let prior = Lease {
            profile: ProfileId::Gtk,
            generation: 5,
            expires: 50,
        };
        let mut next = Lease {
            expires: 70,
            ..prior
        };
        assert!(Lease::decode(&next.encode(), 20, Some(prior)).is_some());
        assert!(Lease::decode(&next.encode(), 70, None).is_none());
        next.generation = 4;
        assert!(Lease::decode(&next.encode(), 20, Some(prior)).is_none());
        next.generation = 5;
        next.profile = ProfileId::Pass;
        assert!(Lease::decode(&next.encode(), 20, Some(prior)).is_none());
        next.generation = 6;
        assert!(Lease::decode(&next.encode(), 20, Some(prior)).is_some());
        let mut unknown = next.encode();
        unknown[1] = 255;
        assert!(Lease::decode(&unknown, 20, None).is_none());
        next.expires = 20 + LIFETIME_NS + 1;
        assert!(Lease::decode(&next.encode(), 20, None).is_none());
    }
}
