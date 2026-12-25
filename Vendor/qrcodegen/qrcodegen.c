/*
 * QR Code generator library (C99) — ISO/IEC 18004 standard compliant encoder.
 */
#include "qrcodegen.h"
#include <limits.h>
#include <stdlib.h>
#include <string.h>

static const int8_t ECC_CODEWORDS_PER_BLOCK[4][41] = {
    {-1,  7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, 30, 28, 28, 28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30},
    {-1, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28},
    {-1, 13, 22, 18, 26, 18, 24, 18, 22, 20, 24, 28, 26, 24, 20, 30, 24, 28, 28, 26, 30, 28, 30, 30, 30, 30, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30},
    {-1, 17, 28, 22, 16, 22, 28, 26, 26, 24, 28, 24, 28, 22, 24, 24, 30, 28, 28, 26, 28, 30, 24, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30},
};

static const int8_t NUM_ERROR_CORRECTION_BLOCKS[4][41] = {
    {-1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 4,  4,  4,  4,  4,  6,  6,  6,  6,  7,  8,  8,  9,  9, 10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25},
    {-1, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5,  5,  8,  9,  9, 10, 10, 11, 13, 14, 16, 17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49},
    {-1, 1, 1, 2, 2, 4, 4, 6, 6, 8, 8,  8, 10, 12, 16, 12, 17, 16, 18, 21, 20, 23, 23, 25, 27, 29, 34, 34, 35, 38, 40, 43, 45, 48, 51, 53, 56, 59, 62, 65, 68},
    {-1, 1, 1, 2, 4, 4, 4, 5, 6, 8, 8, 11, 11, 16, 16, 18, 16, 19, 21, 25, 25, 25, 34, 30, 32, 35, 37, 40, 42, 45, 48, 51, 54, 57, 60, 63, 66, 70, 74, 77, 81},
};

#define PENALTY_N1 3
#define PENALTY_N2 3
#define PENALTY_N3 40
#define PENALTY_N4 10

static bool getModuleBounded(const uint8_t qrcode[], int x, int y) {
    int qrsize = qrcode[0];
    if (x < 0 || x >= qrsize || y < 0 || y >= qrsize) return false;
    int index = y * qrsize + x;
    return ((qrcode[(index >> 3) + 1] >> (index & 7)) & 1) != 0;
}

static void setModuleBounded(uint8_t qrcode[], int x, int y, bool isDark) {
    int qrsize = qrcode[0];
    if (x < 0 || x >= qrsize || y < 0 || y >= qrsize) return;
    int index = y * qrsize + x;
    int bitIndex = index & 7;
    int byteIndex = (index >> 3) + 1;
    if (isDark)
        qrcode[byteIndex] |= (uint8_t)(1 << bitIndex);
    else
        qrcode[byteIndex] &= (uint8_t)~(1 << bitIndex);
}

static void setModuleUnbounded(uint8_t qrcode[], int x, int y, bool isDark) {
    int qrsize = qrcode[0];
    if (0 <= x && x < qrsize && 0 <= y && y < qrsize)
        setModuleBounded(qrcode, x, y, isDark);
}

static int getNumRawDataModules(int ver) {
    int result = (16 * ver + 128) * ver + 64;
    if (ver >= 2) {
        int numAlign = ver / 7 + 2;
        result -= (25 * numAlign - 10) * numAlign - 55;
        if (ver >= 7) result -= 36;
    }
    return result;
}

static int getNumDataCodewords(int version, enum qrcodegen_Ecc ecl) {
    int v = version, e = (int)ecl;
    return getNumRawDataModules(v) / 8 - ECC_CODEWORDS_PER_BLOCK[e][v] * NUM_ERROR_CORRECTION_BLOCKS[e][v];
}

static int getAlignmentPatternPositions(int version, uint8_t result[7]) {
    if (version == 1) return 0;
    int numAlign = version / 7 + 2;
    int step = (version == 32) ? 26 : ((version * 4 + numAlign * 2 + 1) / (numAlign * 2 - 2)) * 2;
    for (int i = numAlign - 1, pos = version * 4 + 10; i >= 1; i--, pos -= step)
        result[i] = (uint8_t)pos;
    result[0] = 6;
    return numAlign;
}

static void drawFinderPattern(int x, int y, uint8_t qrcode[]) {
    for (int dy = -4; dy <= 4; dy++) {
        for (int dx = -4; dx <= 4; dx++) {
            int dist = abs(dx) > abs(dy) ? abs(dx) : abs(dy);
            if (dist != 2 && dist != 4)
                setModuleUnbounded(qrcode, x + dx, y + dy, true);
            else
                setModuleUnbounded(qrcode, x + dx, y + dy, false);
        }
    }
}

static void drawAlignmentPattern(int x, int y, uint8_t qrcode[]) {
    for (int dy = -2; dy <= 2; dy++) {
        for (int dx = -2; dx <= 2; dx++)
            setModuleBounded(qrcode, x + dx, y + dy, abs(dx) == 2 || abs(dy) == 2 || (dx == 0 && dy == 0));
    }
}

static void drawFormatBits(enum qrcodegen_Ecc ecl, enum qrcodegen_Mask mask, uint8_t qrcode[]) {
    static const int table[] = {1, 0, 3, 2};
    int data = table[(int)ecl] << 3 | (int)mask;
    int rem = data;
    for (int i = 0; i < 10; i++)
        rem = (rem << 1) ^ ((rem >> 9) * 0x537);
    int bits = (data << 10 | rem) ^ 0x5412;

    for (int i = 0; i <= 5; i++)
        setModuleBounded(qrcode, 8, i, ((bits >> i) & 1) != 0);
    setModuleBounded(qrcode, 8, 7, ((bits >> 6) & 1) != 0);
    setModuleBounded(qrcode, 8, 8, ((bits >> 7) & 1) != 0);
    setModuleBounded(qrcode, 7, 8, ((bits >> 8) & 1) != 0);
    for (int i = 9; i < 15; i++)
        setModuleBounded(qrcode, 14 - i, 8, ((bits >> i) & 1) != 0);

    int qrsize = qrcode[0];
    for (int i = 0; i < 8; i++)
        setModuleBounded(qrcode, qrsize - 1 - i, 8, ((bits >> i) & 1) != 0);
    for (int i = 8; i < 15; i++)
        setModuleBounded(qrcode, 8, qrsize - 15 + i, ((bits >> i) & 1) != 0);
    setModuleBounded(qrcode, 8, qrsize - 8, true);
}

static void drawVersion(int version, uint8_t qrcode[]) {
    if (version < 7) return;
    int rem = version;
    for (int i = 0; i < 12; i++)
        rem = (rem << 1) ^ ((rem >> 11) * 0x1F25);
    long bits = (long)version << 12 | rem;

    int qrsize = qrcode[0];
    for (int i = 0; i < 18; i++) {
        bool bit = ((bits >> i) & 1) != 0;
        int a = qrsize - 11 + i % 3;
        int b = i / 3;
        setModuleBounded(qrcode, a, b, bit);
        setModuleBounded(qrcode, b, a, bit);
    }
}


static void setFunctionModules(int version, uint8_t qrcode[]) {
    int qrsize = qrcode[0];
    for (int i = 0; i < qrsize; i++) {
        setModuleBounded(qrcode, 6, i, i % 2 == 0);
        setModuleBounded(qrcode, i, 6, i % 2 == 0);
    }
    drawFinderPattern(3, 3, qrcode);
    drawFinderPattern(qrsize - 4, 3, qrcode);
    drawFinderPattern(3, qrsize - 4, qrcode);

    uint8_t alignPatPos[7];
    int numAlign = getAlignmentPatternPositions(version, alignPatPos);
    for (int i = 0; i < numAlign; i++) {
        for (int j = 0; j < numAlign; j++) {
            if (!((i == 0 && j == 0) || (i == 0 && j == numAlign - 1) || (i == numAlign - 1 && j == 0)))
                drawAlignmentPattern(alignPatPos[i], alignPatPos[j], qrcode);
        }
    }
    drawVersion(version, qrcode);
}

static uint8_t reedSolomonMultiply(uint8_t x, uint8_t y) {
    uint8_t z = 0;
    for (int i = 7; i >= 0; i--) {
        z = (uint8_t)((z << 1) ^ ((z >> 7) * 0x11D));
        z ^= ((y >> i) & 1) * x;
    }
    return z;
}

static void reedSolomonComputeDivisor(int degree, uint8_t result[]) {
    memset(result, 0, (size_t)degree * sizeof(uint8_t));
    result[degree - 1] = 1;
    uint8_t root = 1;
    for (int i = 0; i < degree; i++) {
        for (int j = 0; j < degree; j++) {
            result[j] = reedSolomonMultiply(result[j], root);
            if (j + 1 < degree)
                result[j] ^= result[j + 1];
        }
        root = reedSolomonMultiply(root, 0x02);
    }
}

static void reedSolomonComputeRemainder(const uint8_t data[], int dataLen, const uint8_t generator[], int degree, uint8_t result[]) {
    memset(result, 0, (size_t)degree * sizeof(uint8_t));
    for (int i = 0; i < dataLen; i++) {
        uint8_t factor = data[i] ^ result[0];
        memmove(&result[0], &result[1], (size_t)(degree - 1) * sizeof(uint8_t));
        result[degree - 1] = 0;
        for (int j = 0; j < degree; j++)
            result[j] ^= reedSolomonMultiply(generator[j], factor);
    }
}

static void addEccAndInterleave(uint8_t data[], int version, enum qrcodegen_Ecc ecl, uint8_t result[]) {
    int numBlocks = NUM_ERROR_CORRECTION_BLOCKS[(int)ecl][version];
    int blockEccLen = ECC_CODEWORDS_PER_BLOCK[(int)ecl][version];
    int rawCodewords = getNumRawDataModules(version) / 8;
    int dataLen = rawCodewords - blockEccLen * numBlocks;
    int numShortBlocks = numBlocks - rawCodewords % numBlocks;
    int shortBlockDataLen = rawCodewords / numBlocks - blockEccLen;

    uint8_t rsdiv[30];
    reedSolomonComputeDivisor(blockEccLen, rsdiv);

    const uint8_t *dat = data;
    uint8_t ecc[30];
    for (int i = 0; i < numBlocks; i++) {
        int datLen = shortBlockDataLen + (i < numShortBlocks ? 0 : 1);
        reedSolomonComputeRemainder(dat, datLen, rsdiv, blockEccLen, ecc);
        for (int j = 0, k = i; j < datLen; j++, k += numBlocks) {
            if (j == shortBlockDataLen) k -= numShortBlocks;
            result[k] = dat[j];
        }
        for (int j = 0, k = dataLen + i; j < blockEccLen; j++, k += numBlocks)
            result[k] = ecc[j];
        dat += datLen;
    }
}

static void applyMask(const uint8_t functionModules[], uint8_t qrcode[], enum qrcodegen_Mask mask) {
    int qrsize = qrcode[0];
    for (int y = 0; y < qrsize; y++) {
        for (int x = 0; x < qrsize; x++) {
            if (getModuleBounded(functionModules, x, y)) continue;
            bool invert = false;
            switch ((int)mask) {
                case 0: invert = (x + y) % 2 == 0; break;
                case 1: invert = y % 2 == 0; break;
                case 2: invert = x % 3 == 0; break;
                case 3: invert = (x + y) % 3 == 0; break;
                case 4: invert = (x / 3 + y / 2) % 2 == 0; break;
                case 5: invert = x * y % 2 + x * y % 3 == 0; break;
                case 6: invert = (x * y % 2 + x * y % 3) % 2 == 0; break;
                case 7: invert = ((x + y) % 2 + x * y % 3) % 2 == 0; break;
            }
            bool val = getModuleBounded(qrcode, x, y);
            setModuleBounded(qrcode, x, y, val ^ invert);
        }
    }
}

static int finderPenaltyCountPatterns(const int runHistory[7], int qrsize) {
    int n = runHistory[1];
    bool core = n > 0 && runHistory[2] == n && runHistory[3] == n * 3 && runHistory[4] == n && runHistory[5] == n;
    (void)qrsize;
    return (core && runHistory[0] >= n * 4 && runHistory[6] >= n) ? 1 : 0;
}

static int finderPenaltyTerminateAndCount(bool currentRunColor, int currentRunLength, int runHistory[7], int qrsize) {
    if (currentRunColor) {
        memmove(&runHistory[1], &runHistory[0], 6 * sizeof(int));
        runHistory[0] = currentRunLength;
        currentRunLength = 0;
    }
    memmove(&runHistory[1], &runHistory[0], 6 * sizeof(int));
    runHistory[0] = currentRunLength;
    return finderPenaltyCountPatterns(runHistory, qrsize);
}

static long getPenaltyScore(const uint8_t qrcode[]) {
    int qrsize = qrcode[0];
    long result = 0;

    for (int y = 0; y < qrsize; y++) {
        bool runColor = false;
        int runX = 0;
        int runHistory[7] = {0};
        for (int x = 0; x < qrsize; x++) {
            bool color = getModuleBounded(qrcode, x, y);
            if (color == runColor) {
                runX++;
                if (runX == 5) result += PENALTY_N1;
                else if (runX > 5) result++;
            } else {
                memmove(&runHistory[1], &runHistory[0], 6 * sizeof(int));
                runHistory[0] = runX;
                if (!runColor)
                    result += finderPenaltyCountPatterns(runHistory, qrsize) * PENALTY_N3;
                runColor = color;
                runX = 1;
            }
        }
        result += finderPenaltyTerminateAndCount(runColor, runX, runHistory, qrsize) * PENALTY_N3;
    }

    for (int x = 0; x < qrsize; x++) {
        bool runColor = false;
        int runY = 0;
        int runHistory[7] = {0};
        for (int y = 0; y < qrsize; y++) {
            bool color = getModuleBounded(qrcode, x, y);
            if (color == runColor) {
                runY++;
                if (runY == 5) result += PENALTY_N1;
                else if (runY > 5) result++;
            } else {
                memmove(&runHistory[1], &runHistory[0], 6 * sizeof(int));
                runHistory[0] = runY;
                if (!runColor)
                    result += finderPenaltyCountPatterns(runHistory, qrsize) * PENALTY_N3;
                runColor = color;
                runY = 1;
            }
        }
        result += finderPenaltyTerminateAndCount(runColor, runY, runHistory, qrsize) * PENALTY_N3;
    }

    for (int y = 0; y < qrsize - 1; y++) {
        for (int x = 0; x < qrsize - 1; x++) {
            bool color = getModuleBounded(qrcode, x, y);
            if (color == getModuleBounded(qrcode, x + 1, y) &&
                color == getModuleBounded(qrcode, x, y + 1) &&
                color == getModuleBounded(qrcode, x + 1, y + 1))
                result += PENALTY_N2;
        }
    }

    int dark = 0;
    for (int y = 0; y < qrsize; y++) {
        for (int x = 0; x < qrsize; x++) {
            if (getModuleBounded(qrcode, x, y)) dark++;
        }
    }
    int total = qrsize * qrsize;
    int k = (int)((labs(dark * 20L - total * 10L) + total - 1) / total) - 1;
    if (k < 0) k = 0;
    result += k * PENALTY_N4;
    return result;
}

static void markFunctionMask(int version, uint8_t fnMask[]) {
    int qrsize = version * 4 + 17;
    memset(fnMask, 0, (size_t)((qrsize * qrsize + 7) / 8 + 1));
    fnMask[0] = (uint8_t)qrsize;

    // Timing lines
    for (int i = 0; i < qrsize; i++) {
        setModuleBounded(fnMask, 6, i, true);
        setModuleBounded(fnMask, i, 6, true);
    }
    // Finder + separators + format areas
    for (int y = 0; y < 9; y++)
        for (int x = 0; x < 9; x++) setModuleBounded(fnMask, x, y, true);
    for (int y = 0; y < 9; y++)
        for (int x = qrsize - 8; x < qrsize; x++) setModuleBounded(fnMask, x, y, true);
    for (int y = qrsize - 8; y < qrsize; y++)
        for (int x = 0; x < 9; x++) setModuleBounded(fnMask, x, y, true);

    // Alignment
    uint8_t alignPatPos[7];
    int numAlign = getAlignmentPatternPositions(version, alignPatPos);
    for (int i = 0; i < numAlign; i++) {
        for (int j = 0; j < numAlign; j++) {
            if (!((i == 0 && j == 0) || (i == 0 && j == numAlign - 1) || (i == numAlign - 1 && j == 0))) {
                for (int dy = -2; dy <= 2; dy++)
                    for (int dx = -2; dx <= 2; dx++)
                        setModuleBounded(fnMask, alignPatPos[i] + dx, alignPatPos[j] + dy, true);
            }
        }
    }

    // Version blocks
    if (version >= 7) {
        for (int i = 0; i < 6; i++) {
            for (int j = 0; j < 3; j++) {
                setModuleBounded(fnMask, qrsize - 11 + j, i, true);
                setModuleBounded(fnMask, i, qrsize - 11 + j, true);
            }
        }
    }
}

static void placeCodewords(const uint8_t data[], int dataLen, const uint8_t fnMask[], uint8_t qrcode[]) {
    int qrsize = qrcode[0];
    int i = 0;
    for (int right = qrsize - 1; right >= 1; right -= 2) {
        if (right == 6) right = 5;
        for (int vert = 0; vert < qrsize; vert++) {
            for (int j = 0; j < 2; j++) {
                int x = right - j;
                bool upward = ((right + 1) & 2) == 0;
                int y = upward ? qrsize - 1 - vert : vert;
                if (!getModuleBounded(fnMask, x, y) && i < dataLen * 8) {
                    bool bit = ((data[i >> 3] >> (7 - (i & 7))) & 1) != 0;
                    setModuleBounded(qrcode, x, y, bit);
                    i++;
                }
            }
        }
    }
}

static void appendBitsToBuffer(unsigned int val, int numBits, uint8_t buffer[], int *bitLen) {
    for (int i = numBits - 1; i >= 0; i--, (*bitLen)++)
        buffer[*bitLen >> 3] |= (uint8_t)(((val >> i) & 1) << (7 - (*bitLen & 7)));
}

bool qrcodegen_encodeBinary(uint8_t dataAndTemp[], size_t dataLen, uint8_t qrcode[],
                            enum qrcodegen_Ecc ecl, int minVersion, int maxVersion,
                            enum qrcodegen_Mask mask, bool boostEcl) {
    if (minVersion < qrcodegen_VERSION_MIN) minVersion = qrcodegen_VERSION_MIN;
    if (maxVersion > qrcodegen_VERSION_MAX) maxVersion = qrcodegen_VERSION_MAX;
    if (minVersion > maxVersion || dataLen > 2953) return false;

    int version = minVersion;
    for (; version <= maxVersion; version++) {
        int ccBits = (version <= 9) ? 8 : 16;
        size_t dataCapacityBits = (size_t)getNumDataCodewords(version, ecl) * 8;
        size_t usedBits = 4 + (size_t)ccBits + dataLen * 8;
        if (usedBits <= dataCapacityBits) break;
    }
    if (version > maxVersion) return false;

    if (boostEcl) {
        static const enum qrcodegen_Ecc order[] = {
            qrcodegen_Ecc_HIGH, qrcodegen_Ecc_QUARTILE, qrcodegen_Ecc_MEDIUM
        };
        int ccBits = (version <= 9) ? 8 : 16;
        size_t usedBits = 4 + (size_t)ccBits + dataLen * 8;
        for (int i = 0; i < 3; i++) {
            if ((int)order[i] > (int)ecl && usedBits <= (size_t)getNumDataCodewords(version, order[i]) * 8) {
                ecl = order[i];
                break;
            }
        }
    }

    int dataCapacityBytes = getNumDataCodewords(version, ecl);
    uint8_t *rawData = qrcode; // temporary scratch before final render
    memset(rawData, 0, (size_t)dataCapacityBytes);
    int bitLen = 0;
    appendBitsToBuffer(0x4, 4, rawData, &bitLen);
    appendBitsToBuffer((unsigned int)dataLen, (version <= 9) ? 8 : 16, rawData, &bitLen);

    // Move input data safely via tempBuffer (dataAndTemp has input at front; copy into temp tail or separate local)
    uint8_t payload[3000];
    memcpy(payload, dataAndTemp, dataLen);
    for (size_t i = 0; i < dataLen; i++)
        appendBitsToBuffer(payload[i], 8, rawData, &bitLen);

    int dataCapacityBits = dataCapacityBytes * 8;
    int terminatorBits = dataCapacityBits - bitLen;
    if (terminatorBits > 4) terminatorBits = 4;
    appendBitsToBuffer(0, terminatorBits, rawData, &bitLen);
    appendBitsToBuffer(0, (8 - (bitLen & 7)) & 7, rawData, &bitLen);

    for (uint8_t padByte = 0xEC; bitLen < dataCapacityBits; padByte ^= 0xEC ^ 0x11)
        appendBitsToBuffer(padByte, 8, rawData, &bitLen);

    // Interleave & append ECC into dataAndTemp
    int allCodewords = getNumRawDataModules(version) / 8;
    uint8_t dataBuf[3000];
    memcpy(dataBuf, rawData, (size_t)dataCapacityBytes);
    addEccAndInterleave(dataBuf, version, ecl, dataAndTemp);

    // Build function module mask in scratch, then populate qrcode
    uint8_t fnMask[qrcodegen_BUFFER_LEN_MAX];
    markFunctionMask(version, fnMask);

    int qrsize = version * 4 + 17;
    memset(qrcode, 0, (size_t)((qrsize * qrsize + 7) / 8 + 1));
    qrcode[0] = (uint8_t)qrsize;
    setFunctionModules(version, qrcode);
    placeCodewords(dataAndTemp, allCodewords, fnMask, qrcode);

    // Evaluate masks
    if (mask == qrcodegen_Mask_AUTO) {
        long minPenalty = LONG_MAX;
        enum qrcodegen_Mask bestMask = qrcodegen_Mask_0;
        for (int i = 0; i < 8; i++) {
            enum qrcodegen_Mask m = (enum qrcodegen_Mask)i;
            applyMask(fnMask, qrcode, m);
            drawFormatBits(ecl, m, qrcode);
            long pen = getPenaltyScore(qrcode);
            if (pen < minPenalty) {
                bestMask = m;
                minPenalty = pen;
            }
            applyMask(fnMask, qrcode, m); // revert
        }
        mask = bestMask;
    }
    applyMask(fnMask, qrcode, mask);
    drawFormatBits(ecl, mask, qrcode);
    return true;
}

bool qrcodegen_encodeText(const char *text, uint8_t tempBuffer[], uint8_t qrcode[],
                          enum qrcodegen_Ecc ecl, int minVersion, int maxVersion,
                          enum qrcodegen_Mask mask, bool boostEcl) {
    if (!text) return false;
    size_t len = strlen(text);
    if (len > 2953) return false;
    memcpy(tempBuffer, text, len);
    return qrcodegen_encodeBinary(tempBuffer, len, qrcode, ecl, minVersion, maxVersion, mask, boostEcl);
}

int qrcodegen_getSize(const uint8_t qrcode[]) {
    return qrcode[0];
}

bool qrcodegen_getModule(const uint8_t qrcode[], int x, int y) {
    int qrsize = qrcode[0];
    if (x < 0 || x >= qrsize || y < 0 || y >= qrsize) return false;
    return getModuleBounded(qrcode, x, y);
}
