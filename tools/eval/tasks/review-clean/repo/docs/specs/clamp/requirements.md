# Clamping: requirements

Every argument is a whole number that fits in 64 bits, already checked by the caller, and the low limit is never above
the high one.

R1. THE function `clamp <n> <low> <high>` SHALL print `<low>` when n is below it, `<high>` when n is above it, and n otherwise.
Both limits count as inside. It returns 0.
