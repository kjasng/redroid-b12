#include <android/sharedmem.h>
#include <fcntl.h>
#include <stdio.h>
#include <unistd.h>
int main(void) {
    int fd = ASharedMemory_create("chrome-check", 4096);
    int seals = fd < 0 ? -1 : fcntl(fd, F_GET_SEALS);
    printf("fd=%d seals=%d\n", fd, seals);
    if (fd >= 0) close(fd);
    return seals < 0 || (seals & 6) != 6;
}
