let obj = json(ARGV[0]);
if (type(obj) != 'object')
    exit(2);
for (let k in keys(obj)) {
    if (!match(k, /^[A-Za-z0-9_.-]{1,63}$/)) {
        warn("EXITRD_UNSUPPORTED_KEY ", sprintf("%J", k), "\n");
        exit(2);
    }
    print(k, "\n");
}
