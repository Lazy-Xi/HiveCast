import java.nio.file.*;
import java.security.*;
import java.security.cert.*;
import java.util.HexFormat;
import net.jsign.*;
import net.jsign.bouncycastle.asn1.ASN1Sequence;
import net.jsign.bouncycastle.asn1.ASN1OctetString;
import net.jsign.bouncycastle.operator.jcajce.JcaDigestCalculatorProviderBuilder;
import net.jsign.bouncycastle.cms.jcajce.JcaSignerInfoVerifierBuilder;

class VerifyWindows {
    public static void main(String[] args) throws Exception {
        X509Certificate cert;
        try (var input = Files.newInputStream(Path.of(args[0]))) {
            cert = (X509Certificate) CertificateFactory.getInstance("X.509").generateCertificate(input);
        }
        ReleaseKey.checkCertificate(cert);
        var verifier = new JcaSignerInfoVerifierBuilder(new JcaDigestCalculatorProviderBuilder().build()).build(cert.getPublicKey());
        for (int i = 1; i <= 2; i++) {
            try (Signable binary = Signable.of(Path.of(args[i]).toFile())) {
                var signatures = binary.getSignatures();
                if (signatures.size() != 1) throw new SignatureException("Expected one signature");
                var cms = signatures.get(0);
                var signers = cms.getSignerInfos().getSigners();
                if (signers.size() != 1 || !signers.iterator().next().verify(verifier))
                    throw new SignatureException("Authenticode verification failed");
                var content = ASN1Sequence.getInstance(cms.getSignedContent().getContent());
                var info = ASN1Sequence.getInstance(content.getObjectAt(1));
                var digest = ASN1OctetString.getInstance(info.getObjectAt(1)).getOctets();
                if (!MessageDigest.isEqual(digest, binary.computeDigest(DigestAlgorithm.SHA256)))
                    throw new SignatureException("Executable digest mismatch");
                System.out.println("Verified " + args[i]);
            }
        }
        Path manifest = Path.of(args[3]);
        Signature signature = Signature.getInstance("SHA256withRSA");
        signature.initVerify(cert);
        signature.update(Files.readAllBytes(manifest));
        if (!signature.verify(Files.readAllBytes(Path.of(manifest + ".sig"))))
            throw new SignatureException("Manifest signature mismatch");
        for (String line : Files.readAllLines(manifest)) {
            String[] item = line.split("  ", 2);
            byte[] data = Files.readAllBytes(manifest.resolveSibling(item[1]));
            if (!MessageDigest.isEqual(HexFormat.of().parseHex(item[0]), MessageDigest.getInstance("SHA-256").digest(data)))
                throw new SignatureException("Checksum mismatch: " + item[1]);
        }
    }
}
