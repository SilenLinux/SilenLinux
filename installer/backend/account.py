"""Password hashing and the Fedora Anaconda account-label compatibility hook."""
import ctypes
import os
import re


# libxcrypt's 512-byte passphrase buffer includes the terminating NUL.
MAX_PASSWORD_BYTES = 511


def password_bytes(password):
    try:
        encoded = password.encode("utf-8")
    except UnicodeEncodeError:
        raise ValueError("Invalid password encoding") from None
    if not 1 <= len(encoded) <= MAX_PASSWORD_BYTES or re.search(rb"[\x00-\x1f\x7f]", encoded):
        raise ValueError("Enter a password of 1 to 511 UTF-8 bytes without control characters")
    return encoded


def hash_password(password):
    encoded = password_bytes(password)
    crypt = ctypes.CDLL("libcrypt.so.2")
    crypt.crypt_gensalt.argtypes = (ctypes.c_char_p, ctypes.c_ulong, ctypes.c_char_p,
                                   ctypes.c_int)
    crypt.crypt_gensalt.restype = ctypes.c_char_p
    crypt.crypt.argtypes = (ctypes.c_char_p, ctypes.c_char_p)
    crypt.crypt.restype = ctypes.c_char_p
    salt = crypt.crypt_gensalt(b"$y$", 0, None, 0)
    hashed = crypt.crypt(encoded, salt) if salt else None
    if not hashed or not re.fullmatch(rb"\$y\$(?:[a-zA-Z0-9./]+\$){2}[a-zA-Z0-9./]{43}", hashed):
        raise ValueError("Could not prepare the account password")
    return hashed.decode("ascii")


def fix_anaconda_account_labels():
    from pyanaconda.core import users, util

    set_password = users.set_user_password

    def set_target_password(username, password, is_crypted, lock, root="/"):
        if root != "/mnt/sysroot":
            raise RuntimeError("Unexpected Anaconda account target")
        # shadow-utils 4.19+ skips SELinux labeling when invoked with -R.
        # Relabel the database and its persistent lock after useradd.
        # chpasswd transitions to passwd_t and needs the lock and backups too.
        files = ["/etc/passwd", "/etc/shadow", "/etc/group", "/etc/gshadow"]
        auxiliary = [path + "-" for path in files] + ["/etc/.pwd.lock"]
        files.extend(path for path in auxiliary if os.path.lexists(root + path))
        if util.execWithRedirect("restorecon", ["-Fv", *files], root=root):
            raise RuntimeError("Could not restore SELinux labels on the target account files")
        set_password(username, password, is_crypted, lock, root)

    users.set_user_password = set_target_password
