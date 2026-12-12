'use strict';

// Almacén en memoria con la misma interfaz que AlmacenFirestore, para las pruebas.
class AlmacenEnMemoria {
  constructor() {
    this.datos = new Map();
    this.fallarEnRuta = null;
  }

  async get(ruta) {
    const doc = this.datos.get(ruta);
    return doc ? JSON.parse(JSON.stringify(doc)) : null;
  }

  async set(ruta, valor) {
    if (this.fallarEnRuta && ruta.startsWith(this.fallarEnRuta)) {
      throw new Error(`Fallo simulado al escribir en ${ruta}`);
    }
    this.datos.set(ruta, JSON.parse(JSON.stringify(valor)));
  }

  async delete(ruta) {
    this.datos.delete(ruta);
  }

  async list(coleccion, campo, valor) {
    const resultados = [];
    for (const [ruta, doc] of this.datos.entries()) {
      if (ruta.startsWith(`${coleccion}/`) && doc[campo] === valor) {
        // Igual que Firestore: cada resultado incluye el id del documento.
        resultados.push({
          ...JSON.parse(JSON.stringify(doc)),
          id: doc.id ?? ruta.slice(coleccion.length + 1),
        });
      }
    }
    return { datos: resultados, siguienteCursor: null };
  }

  async listNotificaciones(uid, cursor, limite = 20) {
    // Filtra por usuario antes de ordenar y paginar (idéntico al índice compuesto de Firestore)
    const delUsuario = [];
    for (const [ruta, doc] of this.datos.entries()) {
      if (ruta.startsWith('notificaciones/') && doc.uid === uid) {
        delUsuario.push(JSON.parse(JSON.stringify(doc)));
      }
    }

    delUsuario.sort((a, b) => {
      const cmpFecha = String(b.creada || '').localeCompare(
        String(a.creada || ''),
      );
      if (cmpFecha !== 0) return cmpFecha;
      return String(b.id || '').localeCompare(String(a.id || ''));
    });

    let filtrados = delUsuario;
    if (cursor) {
      const [cursorFecha, cursorId] = String(cursor).split('|');
      filtrados = delUsuario.filter(
        (item) =>
          item.creada < cursorFecha ||
          (item.creada === cursorFecha && item.id < cursorId),
      );
    }

    const datos = filtrados.slice(0, limite);
    const ultimo = datos.at(-1);

    return {
      datos,
      siguienteCursor:
        datos.length === limite && ultimo
          ? `${ultimo.creada}|${ultimo.id}`
          : null,
    };
  }

  async atomic(operacion) {
    // Copia de aislamiento transaccional: solo confirma si toda la operación tiene éxito
    const instantanea = new Map();
    for (const [clave, valor] of this.datos.entries()) {
      instantanea.set(clave, JSON.parse(JSON.stringify(valor)));
    }

    const resultado = await operacion({
      get: async (ruta) => {
        const doc = instantanea.get(ruta);
        return doc ? JSON.parse(JSON.stringify(doc)) : null;
      },
      set: (ruta, valor) => {
        if (this.fallarEnRuta && ruta.startsWith(this.fallarEnRuta)) {
          throw new Error(`Fallo simulado en transacción al escribir ${ruta}`);
        }
        instantanea.set(ruta, JSON.parse(JSON.stringify(valor)));
      },
      delete: (ruta) => {
        instantanea.delete(ruta);
      },
    });

    this.datos = instantanea;
    return resultado;
  }
}

module.exports = { AlmacenEnMemoria };
