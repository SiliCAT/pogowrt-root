/* Layout-specific release. Only after reverse pivot and continuity checks.
 * Mount identities come from the actual startup state, not fixed IDs. */
struct layout_state {int boot,rom,upper,live; unsigned bma,bmi,rma,rmi,uma,umi,lma,lmi;};
static struct layout_state layout;
static void require_mount(const char *path,int id,unsigned ma,unsigned mi,const char *type,const char *mode){
    FILE *f=fopen("/proc/self/mountinfo","r");need(f!=NULL,"mount identity info");
    char line[8192],p[512],root[512],vfs[512],fs[64],src[512],super[4096];
    int n=0,ok=0,actual;unsigned a,b;
    while(fgets(line,sizeof(line),f)){
        if(sscanf(line,"%d %*d %u:%u %511s %511s %511s",&actual,&a,&b,root,p,vfs)!=6||strcmp(p,path))continue;
        n++;
        char *sep=strstr(line," - ");
        if(sep&&sscanf(sep+3,"%63s %511s %4095s",fs,src,super)==3){
            printf("EXITRD_MOUNT_ID path=%s id=%d mm=%u:%u fs=%s vfs=%s super=%s\n",p,actual,a,b,fs,vfs,super);
            if(actual==id&&a==ma&&b==mi&&!strcmp(root,"/")&&!strcmp(fs,type)&&option_is(vfs,mode)&&option_is(super,mode))ok++;
        }
    }
    need(!ferror(f),"mountinfo read");fclose(f);need(n==1&&ok==1,"recorded mount identity");
}
static void load_layout(void){
    FILE *f=fopen("/.exitrd/exitrd/storage.state","r");need(f!=NULL,"storage.state");
    int n=fscanf(f,"%d %u:%u %d %u:%u %d %u:%u %d %u:%u",&layout.boot,&layout.bma,&layout.bmi,&layout.rom,&layout.rma,&layout.rmi,&layout.upper,&layout.uma,&layout.umi,&layout.live,&layout.lma,&layout.lmi);
    fclose(f);need(n==12&&layout.boot>0&&layout.rom>0&&layout.upper>0&&layout.live>0,"storage.state format");
    require_mount("/.exitrd/storage/boot",layout.boot,layout.bma,layout.bmi,"vfat","rw");
    require_mount("/rom",layout.rom,layout.rma,layout.rmi,"squashfs","ro");
    require_mount("/overlay",layout.upper,layout.uma,layout.umi,"ext4","rw");
    require_mount("/",layout.live,layout.lma,layout.lmi,"overlay","rw");
}
static void loop_release(const char *dev,const char *back,int ro,unsigned ma,unsigned mi){
    int fd=open(dev,O_RDONLY|O_CLOEXEC|O_NOFOLLOW);
    need(fd>=0,"loop open");
    struct stat d,b;struct loop_info64 info;
    need(fstat(fd,&d)==0&&S_ISBLK(d.st_mode)&&major(d.st_rdev)==ma&&minor(d.st_rdev)==mi,"loop device identity");
    need(lstat(back,&b)==0&&S_ISREG(b.st_mode),"loop backing file");
    need(ioctl(fd,LOOP_GET_STATUS64,&info)==0&&info.lo_device==(unsigned long long)b.st_dev&&info.lo_inode==(unsigned long long)b.st_ino&&!!(info.lo_flags&LO_FLAGS_READ_ONLY)==ro&&info.lo_offset==0&&info.lo_sizelimit==0,"loop backing identity");
    printf("EXITRD_LOOP_RELEASE dev=%s backing=%s inode=%llu flags=%u\n",dev,back,(unsigned long long)b.st_ino,info.lo_flags);
    need(ioctl(fd,LOOP_CLR_FD,0)==0,"LOOP_CLR_FD");close(fd);
    for(int i=1;i<=50;i++){
        fd=open(dev,O_RDONLY|O_CLOEXEC|O_NOFOLLOW);need(fd>=0,"loop poll open");
        int rc=ioctl(fd,LOOP_GET_STATUS64,&info),e=errno;close(fd);
        if(rc<0&&e==ENXIO){printf("EXITRD_LOOP_DETACHED dev=%s poll=%d\n",dev,i);return;}
        need(rc==0,"loop poll status");usleep(100000);
    }
    need(0,"loop detach deadline");
}
static void release_layout(void){
    require_mount("/sysroot",layout.live,layout.lma,layout.lmi,"overlay","rw");
    require_mount("/storage/boot",layout.boot,layout.bma,layout.bmi,"vfat","rw");
    require_mount("/storage/rom",layout.rom,layout.rma,layout.rmi,"squashfs","ro");
    require_mount("/storage/upper",layout.upper,layout.uma,layout.umi,"ext4","rw");
    puts("EXITRD_PHASE=RELEASE");sync();
    remount_ro("/sysroot","overlay");remount_ro("/storage/upper","ext4");
    un("/sysroot");mount_absent("/sysroot");puts("EXITRD_OLDROOT_RELEASED");
    un("/storage/rom");mount_absent("/storage/rom");
    loop_release("/dev/loop0","/storage/boot/openwrt/pogowrt.squashfs",1,layout.rma,layout.rmi);
    un("/storage/upper");mount_absent("/storage/upper");
    loop_release("/dev/loop1","/storage/boot/openwrt/overlay.img",0,layout.uma,layout.umi);
    remount_ro("/storage/boot","vfat");un("/storage/boot");mount_absent("/storage");
    detached("/dev/loop0");detached("/dev/loop1");
    puts("EXITRD_STORAGE_RELEASED");
}
