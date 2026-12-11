/* Included in the generated B helper after rpc(). */
static char scenario[32];
static void read_scenario(void) {
    FILE *f=fopen("/.f07/f07/scenario","r");
    need(f!=NULL,"scenario file");
    need(fgets(scenario,sizeof(scenario),f)!=NULL,"scenario read");
    fclose(f);scenario[strcspn(scenario,"\n")]=0;
    printf("F07_C_CASE=%s\n",scenario);
}
static void delay18(void){
    unsigned left=18;
    while(left)left=sleep(left);
    puts("F07_D_INJECT_SLEEP_RETURN");
}
static int service_name(const char *s) {
    size_t n=strlen(s);
    if(!n||n>=64)return 0;
    for(size_t i=0;i<n;i++){
        unsigned char c=(unsigned char)s[i];
        if(!isalnum(c)&&c!='-'&&c!='_'&&c!='.')return 0;
    }
    return 1;
}
static int enumerate_once(const char **priority,size_t n,double start,int inject) {
    char names[128][64],line[256];size_t count=0;int bad=0;
    FILE *f=popen("/bin/sh /.f07/f07/list-services","r");
    if(!f){printf("F07_C_ENUM errno=%d\n",errno);return -1;}
    while(fgets(line,sizeof(line),f)){
        if(!strchr(line,'\n')){bad=1;continue;}
        line[strcspn(line,"\n")]=0;
        if(!service_name(line)||count==128){printf("F07_C_ENUM unsupported name=%s\n",line);bad=1;continue;}
        size_t i=0;while(i<count&&strcmp(names[i],line))i++;
        if(i==count){snprintf(names[count],sizeof(names[0]),"%.63s",line);count++;}
    }
    if(ferror(f))bad=1;
    int status=pclose(f);
    printf("F07_C_ENUM count=%zu status=%d unsupported=%d\n",count,status,bad);
    for(size_t i=0;i<count;i++)printf("F07_C_ENUM_NAME=%s\n",names[i]);
    if(status!=0||bad)return -1;
    if(inject){
        int rc=system("/bin/sh /.f07/f07/register-late");
        printf("F07_D_LATE_REGISTER_STATUS=%d\n",rc);
        if(rc!=0)return -1;
    }
    /* Remove event producers in the reference order, but only if listed. */
    for(size_t k=0;k<n;k++)for(size_t i=0;i<count;i++){
        if(strcmp(names[i],priority[k]))continue;
        if(now()-start>6.0)return -1;
        rpc("delete",names[i]);names[i][0]=0;
    }
    for(size_t i=0;i<count;i++){
        if(!names[i][0]||!strcmp(names[i],"ubus"))continue;
        if(now()-start>6.0)return -1;
        rpc("delete",names[i]);
    }
    return 0;
}

static int enumerate_delete(const char **priority,size_t n,double start){
    int inject=!strcmp(scenario,"D02a")||!strcmp(scenario,"D02b");
    int rc=enumerate_once(priority,n,start,inject);
    if(rc||strcmp(scenario,"D02b"))return rc;
    puts("F07_D_ENUM_SECOND_ROUND");
    return enumerate_once(priority,n,start,0);
}
