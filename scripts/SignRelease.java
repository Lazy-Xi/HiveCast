import com.android.apksig.ApkSigner;
import java.nio.file.*;
import java.security.*;
import java.util.*;

class SignRelease {
    public static void main(String[] args) throws Exception {
        Path store = Path.of(args[0]), apk = Path.of(args[1]), target = Path.of(args[2]);
        Path linux = args.length > 3 ? Path.of(args[3]) : null;
        if (!Files.isRegularFile(store) || !Files.isRegularFile(apk)
                || (linux != null && !Files.isRegularFile(linux)))
            throw new IllegalArgumentException("Missing signing input");
        var release = ReleaseKey.load(store, linux == null ? "Android" : "Android + Linux");
        var key = release.key();
        var cert = release.cert();
        var signer = new ApkSigner.SignerConfig.Builder("HiveCast", key, List.of(cert)).build();
        new ApkSigner.Builder(List.of(signer)).setInputApk(apk.toFile()).setOutputApk(target.toFile())
                .setV2SigningEnabled(true).setV3SigningEnabled(true).setV4SigningEnabled(false).build().sign();
        if (linux != null) {
            Signature sig = Signature.getInstance("SHA256withRSA");
            sig.initSign(key);
            sig.update(Files.readAllBytes(linux));
            Files.write(Path.of(linux + ".sig"), sig.sign());
            Files.writeString(Path.of(linux + ".pem"), "-----BEGIN CERTIFICATE-----\n"
                    + Base64.getMimeEncoder(64, new byte[]{10}).encodeToString(cert.getEncoded())
                    + "\n-----END CERTIFICATE-----\n");
        }
    }
}
