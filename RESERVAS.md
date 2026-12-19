# Página de turnos online

Tus clientes piden turno desde una página web con su **nombre y WhatsApp**, sin códigos, y el turno llega a esta app para que lo confirmes.

## Cómo funciona

```
Cliente pide turno en reservar.html?b=barberia-pepe
        │  (nombre + WhatsApp, se recuerda en su teléfono)
        ▼
Supabase (nube): guarda el turno "pendiente"
        │
        ▼
La app lo importa, avisa y lo muestra para CONFIRMAR
        │
        ▼
Confirmás → se abre WhatsApp con el mensaje listo para el cliente
```

- La app sigue funcionando sin internet: si no hay señal, los turnos web esperan en la nube.
- En la nube solo se guardan: nombre, teléfono y los turnos. Nada de ventas, deudas ni caja.
- Un solo proyecto de Supabase atiende a todas las barberías: cada una es un registro con su dirección (`slug`) y su clave privada.

## Uso diario

- **Compartir la página**: *Datos → Página de turnos → Copiar link / Compartir por WhatsApp*.
- **Recibir turnos**: la app revisa sola al abrirse y cada minuto mientras está abierta. Si hay turnos nuevos aparece un aviso en *Turnos* (y una notificación si activaste los avisos).
- **Confirmar**: en Caja aparece el aviso de turnos pendientes, y en la agenda cada turno web muestra **Confirmar y avisar** / **Reagendar** / **Rechazar**. Confirmar abre WhatsApp con el mensaje para el cliente; Reagendar muestra los horarios libres del día, mueve el turno y ofrece el nuevo horario por WhatsApp; Rechazar libera el horario.
- **Cliente nuevo**: si el teléfono no coincide con ningún cliente, la app lo crea con el nombre y WhatsApp que dejó en la página. Si coincide, se vincula al cliente existente.
- **Logo**: *Página de turnos → Logo → Poner* (se ajusta solo a un tamaño chico).

## Puesta en marcha (una sola vez)

1. **Crear el proyecto en la nube**: [supabase.com](https://supabase.com), cuenta gratis y proyecto.
2. **Crear las tablas**: *SQL Editor* → pegá `supabase/esquema.sql` → *Run*.
   - Si el proyecto ya existía con el esquema anterior, ejecutá primero `supabase/actualizacion_reservas_libres.sql` y después el esquema completo.
3. **Conectar la app**: *Project Settings → API* → copiá la **Project URL** y la **publishable/anon key** a `nube.js`.
4. **Publicar los archivos** en GitHub Pages.
5. **Activar la página**: en la app, *Datos → Página de turnos → Crear mi página de turnos*.

## Copia de seguridad

La copia completa de la app incluye la dirección de la página y su **clave**. Con eso se puede reconectar desde otro celular (*Conectar una página existente*).

## Seguridad

- La clave pública de Supabase no da acceso a los datos: los permisos y funciones de `supabase/esquema.sql` protegen todo.
- Cualquiera con el link puede pedir turno, pero: cada horario solo se toma una vez, y un mismo teléfono no puede tener más de 2 turnos sin confirmar.
- La **clave de la página** nunca se comparte con los clientes: solo se usa en la app.

## Límites

- Aviso con la app cerrada: no hay notificaciones push sin un servidor extra. Con la app cerrada, el turno aparece apenas la abrís.
- El WhatsApp de confirmación se abre con el mensaje listo; el envío automático total requiere la API de WhatsApp Business (de Meta), que tiene costo y trámite aparte.
- Plan gratis de Supabase: alcanza para 50 barberías con años de turnos. El proyecto se pausa tras ~1 semana sin uso (se reactiva desde el panel). Para uso comercial permanente conviene el plan pago.
- Los turnos ya importados/confirmados se borran de la nube a los 60 días.

## Archivos

- `reservar.html` — la página pública de reservas.
- `nube.js` — la dirección y clave del servidor.
- `supabase/esquema.sql` — tablas, permisos y funciones de la nube.
- `supabase/actualizacion_reservas_libres.sql` — migración para proyectos con el esquema anterior.
- `index.html` — la app (sección *Página de turnos*).
