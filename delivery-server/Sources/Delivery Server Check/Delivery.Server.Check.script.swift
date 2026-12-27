public import Delivery
public import Delivery_Server

extension Delivery.Server.Check {
    public static let script = #"""
        import { spawn } from "node:child_process";
        import { randomBytes } from "node:crypto";
        import { createRequire } from "node:module";
        import { join, resolve } from "node:path";
        import { createInterface } from "node:readline";

        const sdk = createRequire(join(resolve(process.env.SDK), "index.js"));
        for (const name of Object.keys(process.env)) if (name.startsWith("QSTASH_")) delete process.env[name];

        const secret = randomBytes(32).toString("base64url");
        const base = "http://127.0.0.1:8787";
        const server = spawn("stdbuf", ["-oL", process.env.SERVER], {
          env: { ...process.env, PORT: "8787", DELIVERY_ACCOUNTS_SECRET: secret },
          stdio: ["ignore", "pipe", "inherit"],
        });
        const deliveries = new Map();
        createInterface({ input: server.stdout }).on("line", (line) => {
          const [word, id, signature, hex] = line.split(" ");
          if (word === "delivery") deliveries.set(id, { signature, body: Buffer.from(hex, "hex").toString("utf8") });
        });

        const sleep = (milliseconds) => new Promise((done) => setTimeout(done, milliseconds));
        const expect = (holds, why) => {
          if (!holds) throw new Error(why);
        };
        async function until(what, ask) {
          for (let tries = 0; tries < 300; tries++) {
            const answer = await ask();
            if (answer) return answer;
            expect(server.exitCode === null, "the server ended");
            await sleep(100);
          }
          throw new Error(`${what} did not come within 30 seconds`);
        }

        let call = "the start of our server";
        async function main() {
          await until("an answer of /health", () => fetch(`${base}/health`).then((answer) => answer.ok, () => false));

          call = "opening an account";
          const opened = await fetch(`${base}/accounts/acct_sdk`, { method: "POST", headers: { Authorization: `Bearer ${secret}` } });
          expect(opened.ok, `status ${opened.status}`);
          const { token, signing } = await opened.json();

          call = "loading the SDK";
          const { Client, Receiver } = sdk("@upstash/qstash");
          const client = new Client({ baseUrl: base, token, devMode: false, retry: false });
          const url = "https://example.com/hook";

          call = "publish";
          const { messageId } = await client.publishJSON({ url, body: { hello: "world" }, delay: 3600 });
          expect(messageId, "no message id");

          call = "messages.get";
          const message = await client.messages.get(messageId);
          expect(message.messageId === messageId && message.url === url, `another message: ${JSON.stringify(message)}`);

          call = "messages.cancel";
          await client.messages.cancel(messageId);
          const left = await client.messages.get(messageId).then(() => true, () => false);
          expect(!left, "the cancelled message is still there");

          call = "the signature of a delivery";
          const sent = await client.publishJSON({ url, body: { hello: "again" } });
          const delivery = await until("the delivery", () => deliveries.get(sent.messageId));
          const receiver = new Receiver({ currentSigningKey: signing.current, nextSigningKey: signing.next, devMode: false });
          expect((await receiver.verify({ signature: delivery.signature, body: delivery.body, url })) === true, "not verified");
          const altered = await receiver.verify({ signature: delivery.signature, body: `${delivery.body} `, url }).then((ok) => ok, () => false);
          expect(!altered, "an altered body is verified too");

          console.log("passed: publish, messages.get, messages.cancel, the signature of a delivery");
        }

        try {
          await main();
        } catch (error) {
          console.log(`broke: ${call}: ${`${error?.message || error} ${error?.status ?? ""}`.replaceAll("\n", " ").slice(0, 500)}`);
          process.exitCode = 1;
        } finally {
          server.kill();
        }
        """#
}
