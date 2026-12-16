// Both endpoints are aligned to 512-character blocks.
const hanStart = 0x3400;
const hanEnd = 0xa000;
const blockSize = 512;
const firstBlock = hanStart ~/ blockSize;
const endBlock = hanEnd ~/ blockSize;
String blockFamily(int block) => 'HiveSans-$block';
