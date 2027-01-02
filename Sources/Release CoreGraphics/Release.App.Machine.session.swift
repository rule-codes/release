#if App && os(macOS)
    import CoreGraphics
    public import Release_App

    extension Release.App.Machine {
        public static var session: @Sendable () -> Swift.Bool {
            { isLocked(CGSessionCopyCurrentDictionary()) }
        }

        static func isLocked(_ session: CFDictionary?) -> Swift.Bool {
            guard let session,
                let key = unsafe CFStringCreateWithCString(nil, "CGSSessionScreenIsLocked", CFStringBuiltInEncodings.UTF8.rawValue),
                let value = unsafe CFDictionaryGetValue(session, unsafe Unmanaged.passUnretained(key).toOpaque())
            else { return false }
            let object = unsafe Unmanaged<CFTypeRef>.fromOpaque(value).takeUnretainedValue()
            guard CFGetTypeID(object) == CFBooleanGetTypeID() else { return false }
            return CFBooleanGetValue(unsafe unsafeDowncast(object, to: CFBoolean.self))
        }
    }
#endif
