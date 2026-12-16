import com.android.apksig.ApkSigner;
import java.nio.file.*;
import java.security.*;
import java.util.*;

class SignRelease {
    public static void main(String[] args) throws Exception {
        Path store = Path.of(args[0]), apk = Path.of(args[1]), target = Path.of(args[2]);
        var packages = Arrays.stream(args).skip(3).map(Path::of).toList();
        if (!Files.isRegularFile(store) || !Files.isRegularFile(apk)
                || packages.stream().anyMatch(path -> !Files.isRegularFile(path)))
            throw new IllegalArgumentException("Missing signing input");
        var release = ReleaseKey.load(store, packages.isEmpty() ? "Android" : "Android + Linux");
        var key = release.key();
        var cert = release.cert();
        var signer = new ApkSigner.SignerConfig.Builder("HiveCast", key, List.of(cert)).build();
        new ApkSigner.Builder(List.of(signer)).setInputApk(apk.toFile()).setOutputApk(target.toFile())
                .setV2SigningEnabled(true).setV3SigningEnabled(true).setV4SigningEnabled(false).build().sign();
        for (Path linux : packages) {
            Signature sig = Signature.getInstance("SHA256withRSA");
            sig.initSign(key);
            sig.update(Files.readAllBytes(linux));
            Files.write(Path.of(linux + ".sig"), sig.sign());
        }
        if (!packages.isEmpty()) {
            Files.writeString(Path.of(packages.get(0) + ".pem"), "-----BEGIN CERTIFICATE-----\n"
                    + Base64.getMimeEncoder(64, new byte[]{10}).encodeToString(cert.getEncoded())
                    + "\n-----END CERTIFICATE-----\n");
        }
    }
}
