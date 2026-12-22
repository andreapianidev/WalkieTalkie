package com.immaginet.talky.live.rooms

import org.junit.Assert.assertThrows
import org.junit.Test
import java.security.cert.CertificateException
import java.security.cert.CertificateFactory
import java.security.cert.X509Certificate

/** I certificati qui sotto sono pubblici: li manda il server a chiunque si colleghi. */
class ServerIdentityTest {
    private fun chain(pem: String) = arrayOf(
        CertificateFactory.getInstance("X.509").generateCertificate(pem.trimIndent().byteInputStream()) as X509Certificate
    )

    private val rooms = ServerIdentity(TalkyRoom.SERVER.keys)

    @Test
    fun theRoomServerAndItsSpareAreAccepted() {
        rooms.checkServerTrusted(chain(SERVER), "RSA")
        rooms.checkServerTrusted(chain(SPARE), "RSA")
    }

    @Test
    fun aServerWithTheSameNameAndAnotherKeyIsRefused() {
        assertThrows(CertificateException::class.java) { rooms.checkServerTrusted(chain(IMPOSTOR), "RSA") }
        assertThrows(CertificateException::class.java) { rooms.checkServerTrusted(emptyArray(), "RSA") }
    }

    @Test
    fun publicServersAreTakenAsTheyAre() {
        ServerIdentity(emptySet()).checkServerTrusted(chain(IMPOSTOR), "RSA")
    }

    private companion object {
        const val SERVER = """
            -----BEGIN CERTIFICATE-----
            MIIDSzCCAjOgAwIBAgIBATANBgkqhkiG9w0BAQUFADAuMSwwKgYDVQQDDCNNdXJt
            dXIgQXV0b2dlbmVyYXRlZCBDZXJ0aWZpY2F0ZSB2MjAeFw0yNjExMDkxOTMzNDRa
            Fw00NjExMDQxOTMzNDRaMC4xLDAqBgNVBAMMI011cm11ciBBdXRvZ2VuZXJhdGVk
            IENlcnRpZmljYXRlIHYyMIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA
            zAfV7+DLLXsqDKjzRfVEjtwi7LCAaxzcgUjNCOHKzDuTlzd0QRMepDP7vlPB0CRR
            InaRGZjYosMMs+UKN5BzBPOQe4k6hqw1J79pfuYw5/lJ1eAVXrHwxPNvSx5F03JO
            vbTIG5yyr21i9CIPxNmzDoPltWMBwPaLd4JVJm4iU+Aa0y+GHbg1e4j0Y7RCp2DJ
            KY0tQG922G8v0HehaV5RsdMz7rcSwjdU68osI1qx+JzdYPzdES4bIqnCgMA62fTT
            nRA83BSBvHnNzRip4k0gtrR/IHFpM6RNmfvUAd6NfLP9pcqDB/OUUvImnpd0/5CL
            0UPFAG6LUdvZCKZYokHgVQIDAQABo3QwcjAMBgNVHRMBAf8EAjAAMB0GA1UdJQQW
            MBQGCCsGAQUFBwMBBggrBgEFBQcDAjAdBgNVHQ4EFgQU/dG5rQBV9oeB5hY2BFs0
            SDqZIXwwJAYJYIZIAYb4QgENBBcWFUdlbmVyYXRlZCBmcm9tIG11cm11cjANBgkq
            hkiG9w0BAQUFAAOCAQEATAE/kme8RQCSlc6ZqVJpxRgXrNByNyRV2LEdID+Yq/R2
            wDwSWBIolRh9MEJHIHRpRlRzi3ncqw2EPBlxdiQNamUOnPe9RQVD8yMVNtmPRByC
            X9ter+60D2oO1s4Ul38+sOuJosMEu+Vnn1N5oEciJsvKa71HKTePpGTlz4l/w5DW
            dfPZine337Mg8laZQY4YQUnQBNv4WJNfWStdBeoVtDz/1s+qvlVE5YkBCfp5KvXK
            KIVEkzFyJfJJPH4HALWzjNIcb3uh736PQaVqMOeUNZyrHi97FoE6TP5XXRX3QLTm
            CQgMsWOoaFznIYMsek9Y7R+T0WFSOMR9HYT30P6xsw==
            -----END CERTIFICATE-----
        """
        const val SPARE = """
            -----BEGIN CERTIFICATE-----
            MIIC7DCCAdSgAwIBAgIUFgkQn2Qh4zxDbQP1wf4zg4RGeskwDQYJKoZIhvcNAQEL
            BQAwFjEUMBIGA1UEAwwLVGFsa3kgcm9vbXMwHhcNMjYxMjIyMTgzODE2WhcNNDYx
            MjE3MTgzODE2WjAWMRQwEgYDVQQDDAtUYWxreSByb29tczCCASIwDQYJKoZIhvcN
            AQEBBQADggEPADCCAQoCggEBAL6HyRAlRC3Kr94/lqGSrAogGl5apraS+TvgavaM
            kk2RPUPyQHWWjOdMonesXezfdwMYpBQH7Wwmi6cCHSpxSct0j1BqqQ8jC8EWzCRv
            MH2qPhGDbG91ZGyFsrSKaFQZEA4rFDYaxV0jeMGvHO69UJJrbDwS0Jpgdd5gH0GL
            YIL3lObQTVBgrOrMLPiRzM6wp6FkXjjROBq5MnRnVHDAwKBgYXpSHG2kmst1YiK1
            6iCCF1I4rcU5nnKFvDiJLcVRHtaEDdyv6Se5KAkbRV0KW8oVjCmlNF/K5/DQH2Q6
            EOJAQCtuReYlZw+7Jch5dsB/CE4JXMYWVaEwmVZ2UJp9HZMCAwEAAaMyMDAwHQYD
            VR0OBBYEFF4XJhvI8sEH9TIHb6kCVNQAnTn9MA8GA1UdEwEB/wQFMAMBAf8wDQYJ
            KoZIhvcNAQELBQADggEBAD3ObgEquI7iG0cSpnBhLL5Xxb1YbOCQNEBQ2z00+hbV
            jQNXxi3XwXME6kuU+98EANBBuDCuZ9cpWGJSCXvIm29ocGd274byoAk5H4CaYKEl
            lrZKOn03s753L34yDPOot0FBHY5cjhoe+KkWy03UU5ozMIfo+g9LVnY632JqJU6k
            oemhHn4vCegYtnp4YSRn1+JjB8se5MLcjwwtvCaWBoF/iwiqHzk/VY9GoieYCxzC
            KQwbr+sKbdX5nRHDcoBZFV/+YWAGSR1EMEtNnONZtp2hj0n16uVzPcOLeVjcGYd8
            Ac6u4sQtbgnxn4MNJOv+qF81Se070LfeHP4vdznlxIA=
            -----END CERTIFICATE-----
        """
        const val IMPOSTOR = """
            -----BEGIN CERTIFICATE-----
            MIIDHDCCAgSgAwIBAgIUGB9FbeemKZvvAXH34u4jE8b9EeIwDQYJKoZIhvcNAQEL
            BQAwLjEsMCoGA1UEAwwjTXVybXVyIEF1dG9nZW5lcmF0ZWQgQ2VydGlmaWNhdGUg
            djIwHhcNMjYxMjIyMTg0MDI4WhcNNDYxMjE3MTg0MDI4WjAuMSwwKgYDVQQDDCNN
            dXJtdXIgQXV0b2dlbmVyYXRlZCBDZXJ0aWZpY2F0ZSB2MjCCASIwDQYJKoZIhvcN
            AQEBBQADggEPADCCAQoCggEBAJrJqq/dFgmHfy9F5hEUrN2AHV2UqSwWU7B+oBjc
            9y8xIIYgHEBDYzWRazy6i7FWiqfQj9HQium8f6i1ovIVnR8zSa9TSS8rGnu5CDVo
            QGK9r/G2wYBTS2szZ7lbB9NzzJOUv2Tm2oWpaXr5iF4IbkjWnAKiMBc7P//kheCH
            eKBmA2yr4VTHmi16Na4ScYbb5etVWqQ/0Kl0MWRyvmCnkaSmhH4Hw+713dFaiUso
            gTXdLeGp4b3wTfKgJzxMTfZRrP7CN3fBQSntta68HKe0q+F027q5FGr0b0a2DvOG
            eFVneHTTtzcwib3yzbHLdTaxlyGd31LizLCM0zHe5epBckcCAwEAAaMyMDAwHQYD
            VR0OBBYEFNEI4KjDMwvRFVftrbw9SEyhgGBJMA8GA1UdEwEB/wQFMAMBAf8wDQYJ
            KoZIhvcNAQELBQADggEBAJR+xd7GlxU59OyqA9RsUmJG2C27z+iwiZ9QyikOT09N
            v1bndi1Av/OQlAItuoBVlslz9FlxKP7Ql0iTXX0oBfWnkH9jwhmq3IO3NrWJZo0T
            Gtf5UiQyFH48FRmaj76Hyq96wJyZzIzuNDV35+NAMFsbCBN6PN1Dnsybhp8gInc8
            26eaGs9Iw13IbOglNoX1C+LyUjdsKskg5jBJYHs+tANf3qtVLQVcNp5/5JCn3rQF
            rmdzxhQ4Q0rS5iG4YjXa7NVQLCRbLNYD1xXqC4Ifm7UDCSC3q+unhLQnTq7cwaL7
            YmlWEik5i+GyhvS3Q9heXgfHNqTFgwuA7lRSLVFX7uw=
            -----END CERTIFICATE-----
        """
    }
}
