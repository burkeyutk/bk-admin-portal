// Adapts Express server to AWS Lambda in production, keeps Vite dev server locally.
import compression from "compression";
import express from "express";
import morgan from "morgan";
import serverlessExpress from "@codegenie/serverless-express";

// Paths / flags
const BUILD_PATH = "./build/server/index.js"; // RR server build exports `app` middleware
const DEVELOPMENT = process.env.NODE_ENV === "development";
const PORT = Number.parseInt(process.env.PORT || "3000");

/**
 * Build the Express app (shared between dev & prod).
 * Returns a fully wired Express instance.
 * @returns {Promise<import('express').Express>}
 */
async function createApp() {
  const app = express();
  app.use(compression());
  app.disable("x-powered-by");

  if (DEVELOPMENT) {
    console.log("Starting development server");
    const vite = await import("vite");
    const viteDevServer = await vite.createServer({
      server: { middlewareMode: true },
    });
    app.use(viteDevServer.middlewares);

    // In dev, use index.ts via Vite SSR
    app.use(async (req, res, next) => {
      try {
        const source = await viteDevServer.ssrLoadModule("./server/index.ts");
        return await source.app(req, res, next);
      } catch (error) {
        if (error instanceof Error) {
          viteDevServer.ssrFixStacktrace(error);
        }
        next(error);
      }
    });
  } else {
    console.log("Starting production server (Lambda adapter)");
    // Optional static serving if you also package client assets with the Lambda bundle.
    // If you host assets on S3/CloudFront, this won't be used (and that's fine).
    app.use(
        "/assets",
        express.static("build/client/assets", { immutable: true, maxAge: "1y" })
    );
    app.use(morgan("tiny"));
    app.use(express.static("build/client", { maxAge: "1h" }));

    // React Router server build should export: `export const app = (req, res, next) => {...}`
    const mod = await import(BUILD_PATH);
    app.use(mod.app);
  }

  return app;
}

// Create the app once. Reused for local run and Lambda warm invocations.
const appPromise = createApp();

/**
 * Local dev: start a real HTTP server with Vite middleware.
 * (Exporting the Lambda handler below does not interfere with dev mode.)
 */
if (DEVELOPMENT) {
  const app = await appPromise;
  app.listen(PORT, () => {
    console.log(`Server is running on http://localhost:${PORT}`);
  });
}

/**
 * AWS Lambda handler (production path).
 * Wraps the Express app with serverless-express.
 * Export is ignored locally but used by Lambda at runtime.
 */
/** @type {Function | null} */
let cachedHandler;
/**
 * AWS Lambda handler function
 * @param {Object} event - API Gateway event
 * @param {Object} context - Lambda context
 * @returns {Promise<Object>} API Gateway response
 */
export const handler = async (event, context) => {
  if (!cachedHandler) {
    const app = await appPromise;
    // Create the Lambda adapter once (warm starts reuse it)
    cachedHandler = serverlessExpress({ app });
  }
  if (!cachedHandler) {
    throw new Error('Failed to create Lambda handler');
  }
  return cachedHandler(event, context);
};