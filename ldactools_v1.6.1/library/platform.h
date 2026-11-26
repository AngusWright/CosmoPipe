#ifndef LDAC_PLATFORM_H
#define LDAC_PLATFORM_H

#if !defined(__SIZEOF_LONG__) || !defined(__BYTE_ORDER__) || \
    !defined(__ORDER_LITTLE_ENDIAN__) || !defined(__ORDER_BIG_ENDIAN__)
#error "LDAC requires compiler word-size and byte-order definitions"
#endif

#if __SIZEOF_LONG__ == 8
#define INT64
#elif __SIZEOF_LONG__ != 4
#error "LDAC requires a 32-bit or 64-bit long integer"
#endif

#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
#define BSWAP
#elif __BYTE_ORDER__ != __ORDER_BIG_ENDIAN__
#error "LDAC requires a known byte order"
#endif

#endif
