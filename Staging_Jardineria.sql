CREATE DATABASE Staging_Jardineria;
USE Staging_Jardineria;
Go;

-- Tabla STG_oficina
CREATE TABLE STG_oficina (
    ID_oficina INT,
    Descripcion VARCHAR(10),
    ciudad VARCHAR(30),
    pais VARCHAR(50),
    region VARCHAR(50),
    codigo_postal VARCHAR(10),
    telefono VARCHAR(20),
    linea_direccion1 VARCHAR(50),
    linea_direccion2 VARCHAR(50),
    FechaCarga DATETIME DEFAULT GETDATE(),
    Fuente VARCHAR(100) DEFAULT 'jardineria.dbo.oficina'
);

-- Tabla STG_empleado
CREATE TABLE STG_empleado (
    ID_empleado INT,
    nombre VARCHAR(50),
    apellido1 VARCHAR(50),
    apellido2 VARCHAR(50),
    extension VARCHAR(10),
    email VARCHAR(100),
    ID_oficina INT,
    ID_jefe INT,
    puesto VARCHAR(50),
    FechaCarga DATETIME DEFAULT GETDATE(),
    Fuente VARCHAR(100) DEFAULT 'jardineria.dbo.empleado'
);

-- Tabla STG_Categoria_producto
CREATE TABLE STG_Categoria_producto (
    Id_Categoria INT,
    Desc_Categoria VARCHAR(50),
    descripcion_texto TEXT,
    descripcion_html TEXT,
    imagen VARCHAR(256),
    FechaCarga DATETIME DEFAULT GETDATE(),
    Fuente VARCHAR(100) DEFAULT 'jardineria.dbo.Categoria_producto'
);

-- Tabla STG_cliente
CREATE TABLE STG_cliente (
    ID_cliente INT,
    nombre_cliente VARCHAR(50),
    nombre_contacto VARCHAR(30),
    apellido_contacto VARCHAR(30),
    telefono VARCHAR(15),
    fax VARCHAR(15),
    linea_direccion1 VARCHAR(50),
    linea_direccion2 VARCHAR(50),
    ciudad VARCHAR(50),
    region VARCHAR(50),
    pais VARCHAR(50),
    codigo_postal VARCHAR(10),
    ID_empleado_rep_ventas INT,
    limite_credito NUMERIC(15,2),
    FechaCarga DATETIME DEFAULT GETDATE(),
    Fuente VARCHAR(100) DEFAULT 'jardineria.dbo.cliente'
);

-- Tabla STG_pedido
CREATE TABLE STG_pedido (
    ID_pedido INT,
    fecha_pedido DATE,
    fecha_esperada DATE,
    fecha_entrega DATE,
    estado VARCHAR(15),
    comentarios TEXT,
    ID_cliente INT,
    FechaCarga DATETIME DEFAULT GETDATE(),
    Fuente VARCHAR(100) DEFAULT 'jardineria.dbo.pedido'
);

-- Tabla STG_producto
CREATE TABLE STG_producto (
    ID_producto INT,
    CodigoProducto VARCHAR(15),
    nombre VARCHAR(70),
    Categoria INT,
    dimensiones VARCHAR(25),
    proveedor VARCHAR(50),
    descripcion TEXT,
    cantidad_en_stock SMALLINT,
    precio_venta NUMERIC(15,2),
    precio_proveedor NUMERIC(15,2),
    FechaCarga DATETIME DEFAULT GETDATE(),
    Fuente VARCHAR(100) DEFAULT 'jardineria.dbo.producto'
);

-- Tabla STG_detalle_pedido
CREATE TABLE STG_detalle_pedido (
    ID_detalle_pedido INT,
    ID_pedido INT,
    ID_producto INT,
    cantidad INT,
    precio_unidad NUMERIC(15,2),
    numero_linea SMALLINT,
    FechaCarga DATETIME DEFAULT GETDATE(),
    Fuente VARCHAR(100) DEFAULT 'jardineria.dbo.detalle_pedido'
);

-- Tabla STG_pago
CREATE TABLE STG_pago (
    ID_pago INT,
    ID_cliente INT,
    forma_pago VARCHAR(40),
    id_transaccion VARCHAR(50),
    fecha_pago DATE,
    total NUMERIC(15,2),
    FechaCarga DATETIME DEFAULT GETDATE(),
    Fuente VARCHAR(100) DEFAULT 'jardineria.dbo.pago'
);




USE Staging_Jardineria;

-- Poblar STG_oficina
INSERT INTO STG_oficina (
    ID_oficina, Descripcion, ciudad, pais, region, codigo_postal, 
    telefono, linea_direccion1, linea_direccion2
)
SELECT 
    ID_oficina, Descripcion, ciudad, pais, region, codigo_postal, 
    telefono, linea_direccion1, linea_direccion2
FROM jardineria.dbo.oficina;

-- Poblar STG_empleado
INSERT INTO STG_empleado (
    ID_empleado, nombre, apellido1, apellido2, extension, email, 
    ID_oficina, ID_jefe, puesto
)
SELECT 
    ID_empleado, nombre, apellido1, apellido2, extension, email, 
    ID_oficina, ID_jefe, puesto
FROM jardineria.dbo.empleado;

-- Poblar STG_Categoria_producto
INSERT INTO STG_Categoria_producto (
    Id_Categoria, Desc_Categoria, descripcion_texto, descripcion_html, imagen
)
SELECT 
    Id_Categoria, Desc_Categoria, descripcion_texto, descripcion_html, imagen
FROM jardineria.dbo.Categoria_producto;

-- Poblar STG_cliente
INSERT INTO STG_cliente (
    ID_cliente, nombre_cliente, nombre_contacto, apellido_contacto, 
    telefono, fax, linea_direccion1, linea_direccion2, ciudad, region, 
    pais, codigo_postal, ID_empleado_rep_ventas, limite_credito
)
SELECT 
    ID_cliente, nombre_cliente, nombre_contacto, apellido_contacto, 
    telefono, fax, linea_direccion1, linea_direccion2, ciudad, region, 
    pais, codigo_postal, ID_empleado_rep_ventas, limite_credito
FROM jardineria.dbo.cliente;

-- Poblar STG_pedido
INSERT INTO STG_pedido (
    ID_pedido, fecha_pedido, fecha_esperada, fecha_entrega, estado, 
    comentarios, ID_cliente
)
SELECT 
    ID_pedido, fecha_pedido, fecha_esperada, fecha_entrega, estado, 
    comentarios, ID_cliente
FROM jardineria.dbo.pedido;

-- Poblar STG_producto
INSERT INTO STG_producto (
    ID_producto, CodigoProducto, nombre, Categoria, dimensiones, 
    proveedor, descripcion, cantidad_en_stock, precio_venta, precio_proveedor
)
SELECT 
    ID_producto, CodigoProducto, nombre, Categoria, dimensiones, 
    proveedor, descripcion, cantidad_en_stock, precio_venta, precio_proveedor
FROM jardineria.dbo.producto;

-- Poblar STG_detalle_pedido
INSERT INTO STG_detalle_pedido (
    ID_detalle_pedido, ID_pedido, ID_producto, cantidad, precio_unidad, numero_linea
)
SELECT 
    ID_detalle_pedido, ID_pedido, ID_producto, cantidad, precio_unidad, numero_linea
FROM jardineria.dbo.detalle_pedido;

-- Poblar STG_pago
INSERT INTO STG_pago (
    ID_pago, ID_cliente, forma_pago, id_transaccion, fecha_pago, total
)
SELECT 
    ID_pago, ID_cliente, forma_pago, id_transaccion, fecha_pago, total
FROM jardineria.dbo.pago;




-- Validacion de datos

-- Ejemplo para cliente
SELECT COUNT(*) FROM jardineria.dbo.cliente; 
SELECT COUNT(*) FROM Staging_Jardineria.dbo.STG_cliente;
-- Deben ser iguales




-- Backup de jardineria
BACKUP DATABASE jardineria TO DISK = 'C:\Backups\jardineria_full.bak' WITH INIT;

-- Backup de Staging_Jardineria
BACKUP DATABASE Staging_Jardineria TO DISK = 'C:\Backups\Staging_Jardineria_full.bak' WITH INIT;