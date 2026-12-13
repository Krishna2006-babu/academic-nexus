const {setGlobalOptions} = require("firebase-functions");
const {onCall, HttpsError} = require("firebase-functions/v2/https");
const {defineSecret} = require("firebase-functions/params");
const logger = require("firebase-functions/logger");

const SARVAM_API_KEY = defineSecret("SARVAM_API_KEY");

setGlobalOptions({
  maxInstances: 5,
  region: "asia-south1",
});

exports.chatWithSarvam = onCall(
  {
    secrets: [SARVAM_API_KEY],
    timeoutSeconds: 120,
    memory: "512MiB",
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError(
        "unauthenticated",
        "Please log in to use the AI assistant.",
      );
    }

    const messages = request.data?.messages;

    if (!Array.isArray(messages) || messages.length === 0 || messages.length > 40) {
      throw new HttpsError("invalid-argument", "Invalid chat messages.");
    }

    const validRoles = ["system", "user", "assistant"];

    for (const message of messages) {
      if (
        !message ||
        !validRoles.includes(message.role) ||
        !(
          typeof message.content === "string" ||
          Array.isArray(message.content)
        )
      ) {
        throw new HttpsError("invalid-argument", "Invalid message format.");
      }
    }

    const containsImage = messages.some((message) =>
      Array.isArray(message.content) &&
      message.content.some((part) => part?.type === "image_url"),
    );

    const url = containsImage
      ? "https://api.sarvam.ai/v2/chat/completions"
      : "https://api.sarvam.ai/v1/chat/completions";

    const model = containsImage ? "gemma4" : "sarvam-105b";

    try {
      const response = await fetch(url, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "api-subscription-key": SARVAM_API_KEY.value(),
        },
        body: JSON.stringify({
          model,
          messages,
        }),
      });

      if (!response.ok) {
        logger.error("Sarvam API request failed", {
          status: response.status,
        });

        throw new HttpsError(
          "internal",
          "The AI service is temporarily unavailable. Please try again.",
        );
      }

      const result = await response.json();
      const content = result?.choices?.[0]?.message?.content;

      if (typeof content !== "string" || !content.trim()) {
        throw new HttpsError(
          "internal",
          "The AI service returned an invalid response.",
        );
      }

      return {content};
    } catch (error) {
      if (error instanceof HttpsError) {
        throw error;
      }

      logger.error("Sarvam request error", {
        message: error.message,
      });

      throw new HttpsError(
        "internal",
        "Unable to connect to the AI service. Please try again.",
      );
    }
  },
);