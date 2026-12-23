import os,fcntl,sys,hashlib
want=open(sys.argv[1],'rb').read()
fd=os.open('/dev/i2c-0',os.O_RDWR); fcntl.ioctl(fd,0x0703,0x38)
def w(r,v): os.write(fd,bytes([r,v]))
def rd(r,n=1): os.write(fd,bytes([r])); return os.read(fd,n)
def page(a):
    for r,v in ((0x5e,0x5f),(0x5a,0x20),(0x5a,0),(0x5b,a>>16),(0x5c,a>>8&255),(0x5d,a&255),(0x5a,0x10),(0x5a,0),(0x58,0x21)): w(r,v)
    return rd(0x5f,32)
w(0xff,0xe0); w(0xee,1)
try:
    w(0xff,0xe1); cid=rd(0,2); w(0xff,0xe0)
    if cid!=bytes([0x23,2]): print('chip id',cid.hex()); sys.exit(3)
    w(0x5a,8); w(0x5a,0)
    got=b''.join(page(a) for a in range(0,65536,32))
    w(0x5a,8); w(0x5a,0)
finally:
    w(0xff,0xe0); w(0xee,0); os.close(fd)
bad=[i for i in range(65536) if got[i]!=want[i]]
print('verify',hashlib.sha256(got).hexdigest()[:16],'mismatch',len(bad),[hex(i) for i in bad[:4]])
sys.exit(1 if bad else 0)
