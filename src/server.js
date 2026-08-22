import app from "./app.js";

const port = process.env.PORT || 8082;

app.listen(port, () => {
  console.log(`Server is running on http://127.0.0.1:${port} !!`);
});
