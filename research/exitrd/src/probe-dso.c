/* Deliberately unloadable DSO; no constructor, TLS or NODELETE. */
int probe_value(void) { return 73; }
