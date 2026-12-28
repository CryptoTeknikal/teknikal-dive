import Foundation

#if os(Windows)
    import CWindows

    extension FileHandle {
        public static var nowhere: FileHandle { FileHandle(fileDescriptor: open_nowhere(), closeOnDealloc: true) }
    }
#else
    extension FileHandle {
        public static var nowhere: FileHandle { .nullDevice }
    }
#endif
