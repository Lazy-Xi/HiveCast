import java.nio.file.*;
import java.security.*;
import java.security.cert.X509Certificate;
import java.util.*;
import javax.swing.*;

record ReleaseKey(PrivateKey key, X509Certificate cert) {
    static char[] password(String prompt) throws Exception {
        final JPasswordField field = new JPasswordField(26);
        final char[][] result = new char[1][];
        SwingUtilities.invokeAndWait(() -> {
            JFrame parent = new JFrame();
            parent.setAlwaysOnTop(true);
            parent.setLocationRelativeTo(null);
            try {
                if (JOptionPane.showConfirmDialog(parent, new Object[]{prompt, field},
                        "HiveCast | Release signing", JOptionPane.OK_CANCEL_OPTION,
                        JOptionPane.PLAIN_MESSAGE) == JOptionPane.OK_OPTION)
                    result[0] = field.getPassword();
            } finally {
                field.setText("");
                parent.dispose();
            }
        });
        if (result[0] == null) throw new IllegalStateException("Signing cancelled");
        return result[0];
    }

    static void checkCertificate(X509Certificate cert) throws Exception {
        cert.checkValidity();
        String fingerprint = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(cert.getEncoded()));
        System.out.println("Certificate SHA-256: " + fingerprint);
        if (!fingerprint.equals("4687d061927ee21504088b7a9f6810beea7c0d081abe9fd63d4e093a916790cc"))
            throw new KeyStoreException("Certificate differs from HiveCast release");
    }

    static ReleaseKey load(Path store, String purpose) throws Exception {
        char[] pass = password(store.getFileName() + " | " + purpose
                + "  \u8bf7\u8f93\u5165\u5bc6\u94a5\u5e93\u5bc6\u7801");
        PrivateKey key;
        X509Certificate cert;
        try {
            KeyStore ks = KeyStore.getInstance(store.toFile(), pass);
            List<String> aliases = new ArrayList<>();
            for (String alias : Collections.list(ks.aliases()))
                if (ks.isKeyEntry(alias)) aliases.add(alias);
            if (aliases.size() != 1) throw new KeyStoreException("Expected one signing key");
            String alias = aliases.get(0);
            cert = (X509Certificate)ks.getCertificate(alias);
            checkCertificate(cert);
            try {
                key = (PrivateKey)ks.getKey(alias, pass);
            } catch (UnrecoverableKeyException e) {
                Arrays.fill(pass, '\0');
                pass = password(alias + " | \u8bf7\u8f93\u5165\u79c1\u94a5\u5bc6\u7801");
                key = (PrivateKey)ks.getKey(alias, pass);
            }
        } finally {
            Arrays.fill(pass, '\0');
        }
        return new ReleaseKey(key, cert);
    }
}
