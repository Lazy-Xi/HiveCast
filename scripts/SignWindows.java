import java.nio.file.*;
import java.security.*;
import java.security.cert.X509Certificate;
import java.util.HexFormat;
import net.jsign.*;
import net.jsign.timestamp.TimestampingMode;

class SignWindows {
    public static void main(String[] args) throws Exception {
        var release = ReleaseKey.load(Path.of(args[0]), "Windows + SHA256SUMS.txt");
        var signer = new AuthenticodeSigner(new X509Certificate[]{release.cert()}, release.key())
                .withProgramName("HiveCast")
                .withProgramURL("https://github.com/Lazy-Xi/HiveCast")
                .withDigestAlgorithm(DigestAlgorithm.SHA256)
                .withSignaturesReplaced(true)
                .withTimestampingMode(TimestampingMode.RFC3161)
                .withTimestampingAuthority("http://timestamp.digicert.com");
        Path dir = Path.of(args[1]);
        StringBuilder sums = new StringBuilder();
        for (int i = 2; i < args.length; ++i) {
            Path file = dir.resolve(args[i]);
            if (args[i].endsWith(".exe")) {
                try (Signable binary = Signable.of(file.toFile())) {
                    signer.sign(binary);
                }
            }
            byte[] hash = MessageDigest.getInstance("SHA-256").digest(Files.readAllBytes(file));
            sums.append(HexFormat.of().formatHex(hash)).append("  ").append(args[i]).append('\n');
        }
        Path manifest = Files.writeString(dir.resolve("SHA256SUMS.txt"), sums);
        Signature signature = Signature.getInstance("SHA256withRSA");
        signature.initSign(release.key());
        signature.update(Files.readAllBytes(manifest));
        Files.write(dir.resolve("SHA256SUMS.txt.sig"), signature.sign());
    }
}
