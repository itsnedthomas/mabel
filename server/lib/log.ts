type Fields = { ms?: number; status?: number; code?: string; count?: number };

/** The field types are narrow on purpose: no keys, images, questions or book text can end up in a log. */
export function log(event: string, fields: Fields = {}): void {
  console.log(JSON.stringify({ event, ...fields }));
}
