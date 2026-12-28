#include <fcntl.h>
#include <io.h>
#include <share.h>

#include "cwindows.h"

int32_t open_nowhere(void) {
    int made = -1;
    _sopen_s(&made, "NUL", _O_RDWR | _O_BINARY, _SH_DENYNO, 0);
    return made;
}
