# GradePilot AI multilingual translator

The grading API now exposes `POST /api/grading/translate` for authenticated teachers/admins. It uses the configured local Ollama model and supports English, Hindi, Kannada, Tamil, Telugu, Malayalam, Bengali, Marathi, Gujarati and Urdu as target languages.

The Evaluation Studio includes optional translation controls for the assessment question, student answer and AI feedback. Translation is a separate request: it does not replace the saved student answer, grading evidence, rubric, AI score or teacher score. The original text remains visible and unchanged.

Example request:

```json
{
  "text": "पौधे सूर्य के प्रकाश से भोजन बनाते हैं।",
  "targetLanguage": "English"
}
```

The route requires the existing teacher/admin authentication used by the grading router. It uses the local Ollama model, so translation is subject to the same single-model queue and CPU inference time as grading. No cloud translation service is used.

Note: language names are offered as translation targets; translation quality for each language must be tested on representative examples before claiming production-level support.
