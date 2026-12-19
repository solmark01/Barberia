# Página de turnos online

Tus clientes reservan su turno desde una página web con su **código de reservas**, y el turno llega a esta app con el cliente correcto. Cada barbería tiene su propia página y sus propios datos.

## Cómo funciona

```
Cliente reserva en reservar.html?b=barberia-pepe
        │
        ▼
Supabase (nube): guarda el turno "pendiente"
        │
        ▼
La app (Datos → Página de turnos → Traer turnos web)
importa el turno a la agenda, con su cliente y barbero
```

- La app sigue funcionando sin internet: si no hay señal, los turnos web esperan en la nube.
- En la nube solo se guardan: código de reserva, nombre y teléfono del cliente, y los turnos. Nada de ventas, deudas ni caja.
- Un solo proyecto de Supabase atiende a todas las barberías: cada una es un registro con su dirección (`slug`) y su clave privada.

## Puesta en marcha (una sola vez)

1. **Crear el proyecto en la nube**: entrá a [supabase.com](https://supabase.com), creá una cuenta gratis y un proyecto.
2. **Crear las tablas**: en el proyecto, abrí *SQL Editor*, pegá todo el contenido de `supabase/esquema.sql` y tocá *Run*.
3. **Conectar la app**: en *Project Settings → API* copiá la **Project URL** y la **anon public key**, y pegalas en `nube.js`:
   ```js
   window.NUBE = {
     url: "https://tuproyecto.supabase.co",
     key: "eyJhbGciOi..."
   };
   ```
4. **Publicar los archivos**: subí `index.html`, `reservar.html`, `nube.js`, `sw.js`, etc. a GitHub Pages (como ya lo hacés).
5. **Activar la página de cada barbería**: en la app → *Datos* → *Página de turnos* → *Crear mi página de turnos*. Elegí la dirección, horarios y servicios. Al terminar te muestra el link.

## Uso diario

- **Compartir la página**: *Copiar link* o *Compartir por WhatsApp*.
- **Dar el código a un cliente**: en la ficha del cliente aparece su *Código de reservas* con un botón para mandarlo por WhatsApp.
- **Recibir reservas**: se importan solas al abrir la app (con internet) o con *Traer turnos web*.
- **Cambiar horarios, servicios o barberos**: *Editar* y después *Actualizar*.

## Copia de seguridad

La copia completa de la app (`Datos → Copia de seguridad`) ya incluye la dirección de la página y su **clave**. Guardala igual que siempre: con ella se puede reconectar la página desde otro celular (*Conectar una página existente*).

## Seguridad

- La clave `anon` de Supabase es pública a propósito: no da acceso a los datos. Los permisos y funciones de `supabase/esquema.sql` son los que protegen todo.
- El **código de reservas** no es una contraseña fuerte: sirve para identificar al cliente, no para guardar información sensible. No subas a la nube datos que no quieras exponer.
- La **clave de la página** (secreto) nunca se comparte con los clientes: solo se usa en la app.

## Límites y costos

- Plan gratis de Supabase: alcanza para 50 barberías con años de turnos (los datos mínimos son pocos MB). Limitaciones: el proyecto se pausa tras ~1 semana de inactividad y se reactiva desde el panel.
- Para uso comercial permanente conviene el plan pago (no se pausa).
- La limpieza de turnos ya importados es automática: se borran de la nube a los 60 días.

## Archivos

- `reservar.html` — la página pública de reservas.
- `nube.js` — la dirección y clave del servidor.
- `supabase/esquema.sql` — tablas, permisos y funciones de la nube.
- `index.html` — la app (sección *Página de turnos*).
