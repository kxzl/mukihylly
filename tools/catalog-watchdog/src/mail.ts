/** A plain text mail as raw MIME. The address never appears in this repo: it comes from the Worker secrets. */
export function buildMime(from: string, to: string, subject: string, body: string, now: Date): string {
  const domain = from.split("@")[1] ?? "localhost";
  const id = `${now.getTime().toString(36)}.${Math.random().toString(36).slice(2, 10)}@${domain}`;
  const clean = (s: string) => s.replace(/[\r\n]+/g, " ");
  return [
    `From: ${clean(from)}`,
    `To: ${clean(to)}`,
    `Subject: ${clean(subject)}`,
    `Date: ${now.toUTCString()}`,
    `Message-ID: <${id}>`,
    "MIME-Version: 1.0",
    "Content-Type: text/plain; charset=utf-8",
    "",
    body.replace(/\r?\n/g, "\r\n"),
  ].join("\r\n");
}
