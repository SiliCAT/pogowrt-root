static int service_name(const char *s){
    size_t n=strlen(s);
    if(!n||n>=64)return 0;
    for(size_t i=0;i<n;i++){
        unsigned char c=(unsigned char)s[i];
        if(!isalnum(c)&&c!='-'&&c!='_'&&c!='.')return 0;
    }
    return 1;
}
static int run_script(const char *path,const char *arg){
    pid_t p=fork();
    if(p<0)return -1;
    if(!p){execl(path,path,arg,(char*)NULL);_exit(127);}
    int status;pid_t w;
    do{w=waitpid(p,&status,0);}while(w<0&&errno==EINTR);
    return w==p&&WIFEXITED(status)?WEXITSTATUS(status):-1;
}
static int enumerate_delete(const char **priority,size_t n,double start){
    for(int round=0;round<4;round++){
        char names[128][64],line[256];size_t count=0;int bad=0;
        FILE *f=popen("/bin/sh /.exitrd/exitrd/support/list-services","r");
        if(!f)return -1;
        while(fgets(line,sizeof(line),f)){
            if(!strchr(line,'\n')){bad=1;continue;}
            line[strcspn(line,"\n")]=0;
            if(!service_name(line)||count==128){bad=1;continue;}
            size_t i=0;while(i<count&&strcmp(names[i],line))i++;
            if(i==count){snprintf(names[count],sizeof(names[0]),"%.63s",line);count++;}
        }
        if(ferror(f))bad=1;
        int status=pclose(f);
        printf("EXITRD_ENUM round=%d count=%zu status=%d unsupported=%d\n",round+1,count,status,bad);
        if(status||bad)return -1;
        size_t nonbus=0;
        for(size_t i=0;i<count;i++){printf("EXITRD_ENUM_NAME=%s\n",names[i]);if(strcmp(names[i],"ubus"))nonbus++;}
        if(!nonbus)return 0;
        for(size_t k=0;k<n;k++)for(size_t i=0;i<count;i++){
            if(strcmp(names[i],priority[k]))continue;
            if(now()-start>120.0)return -1;
            rpc("delete",names[i]);names[i][0]=0;
        }
        for(size_t i=0;i<count;i++){
            if(!names[i][0]||!strcmp(names[i],"ubus"))continue;
            if(now()-start>120.0)return -1;
            rpc("delete",names[i]);
        }
        sleep(1);
    }
    /* Bounded rounds do not assert the service set is frozen. */
    puts("EXITRD_ENUM_ROUND_LIMIT");
    return 0;
}
/* Existing frozen K list is discovered in native lexical order.
 * Exclude only the known global storage hook; other layouts need review. */
static void stop_k(void){
    glob_t g={0};
    int rc=glob("/etc/rc.d/K*",0,NULL,&g);
    need(rc==0,"enumerate native K scripts");
    int skipped=0;
    for(size_t i=0;i<g.gl_pathc;i++){
        const char *p=g.gl_pathv[i];
        if(!strcmp(p,"/etc/rc.d/K90umount")){skipped++;continue;}
        int status=run_script(p,"shutdown");
        printf("EXITRD_K_SCRIPT %s rc=%d\n",p,status);
        if(status){globfree(&g);need(0,"K script execution");}
    }
    globfree(&g);need(skipped==1,"expected storage K hook");
}
