
DROP DATABASE IF EXISTS DataMart_Jardineria;
CREATE DATABASE DataMart_Jardineria;
USE DataMart_Jardineria;
GO

CREATE TABLE Dim_Producto (
    producto_key INT IDENTITY(1,1) PRIMARY KEY, -- Clave sustituta (surrogate key)
    producto_id NVARCHAR(15) NOT NULL, -- Código original de la BD Jardinería (codigo_producto)
    nombre NVARCHAR(70) NOT NULL,
    categoria NVARCHAR(50) NOT NULL, -- Proveniente de categoria_producto
    dimensiones NVARCHAR(25) NULL,
    proveedor NVARCHAR(50) NULL,
    descripcion TEXT NULL,
    -- Metadatos útiles para el ETL
    fecha_desde DATETIME NOT NULL DEFAULT GETDATE(), -- Cuándo se insertó este registro
    fecha_hasta DATETIME NULL, -- Hasta cuándo fue válido (para manejo de cambios SCD Tipo 2)
    vigente BIT NOT NULL DEFAULT 1 -- Si es el registro actual
);
GO

CREATE TABLE Dim_Tiempo (
    tiempo_key INT IDENTITY(1,1) PRIMARY KEY, -- Clave sustituta
    fecha DATE NOT NULL UNIQUE, -- La fecha natural (formato YYYY-MM-DD)
    dia TINYINT NOT NULL, -- 1-31
    mes TINYINT NOT NULL, -- 1-12
    ano SMALLINT NOT NULL, -- e.g., 2024
    trimestre TINYINT NOT NULL, -- 1-4
    nombre_mes NVARCHAR(15) NOT NULL, -- 'Enero', 'Febrero'...
    nombre_dia_semana NVARCHAR(15) NOT NULL -- 'Lunes', 'Martes'...
);
GO

CREATE TABLE Dim_Cliente (
    cliente_key INT IDENTITY(1,1) PRIMARY KEY, -- Clave sustituta
    cliente_id INT NOT NULL, -- codigo_cliente original
    nombre_cliente NVARCHAR(50) NOT NULL,
    nombre_contacto NVARCHAR(30) NULL,
    apellido_contacto NVARCHAR(30) NULL,
    telefono NVARCHAR(15) NOT NULL,
    ciudad NVARCHAR(50) NOT NULL,
    pais NVARCHAR(50) NOT NULL,
    fecha_desde DATETIME NOT NULL DEFAULT GETDATE(),
    fecha_hasta DATETIME NULL,
    vigente BIT NOT NULL DEFAULT 1
);
GO

CREATE TABLE Dim_Pedido (
    pedido_key INT IDENTITY(1,1) PRIMARY KEY, -- Clave sustituta
    pedido_id INT NOT NULL, -- codigo_pedido original
    estado NVARCHAR(15) NOT NULL,
    fecha_esperada DATE NULL,
    fecha_entrega DATE NULL,
    comentarios TEXT NULL,
    fecha_desde DATETIME NOT NULL DEFAULT GETDATE(),
    fecha_hasta DATETIME NULL,
    vigente BIT NOT NULL DEFAULT 1
);
GO

CREATE TABLE Hechos_Ventas (
    venta_key BIGINT IDENTITY(1,1) PRIMARY KEY, -- Clave sustituta de la tabla de hechos
    producto_key INT NOT NULL FOREIGN KEY REFERENCES Dim_Producto(producto_key),
    tiempo_key INT NOT NULL FOREIGN KEY REFERENCES Dim_Tiempo(tiempo_key),
    cliente_key INT NOT NULL FOREIGN KEY REFERENCES Dim_Cliente(cliente_key),
    pedido_key INT NOT NULL FOREIGN KEY REFERENCES Dim_Pedido(pedido_key),
    cantidad INT NOT NULL,
    precio_unidad DECIMAL(15,2) NOT NULL,
    total_linea AS (cantidad * precio_unidad), -- Columna calculada
    -- Metadatos
    fecha_carga DATETIME NOT NULL DEFAULT GETDATE()
);
GO

-- Crear índices para mejorar el rendimiento de las consultas
CREATE INDEX IX_Hechos_Ventas_Producto ON Hechos_Ventas (producto_key);
CREATE INDEX IX_Hechos_Ventas_Tiempo ON Hechos_Ventas (tiempo_key);
CREATE INDEX IX_Hechos_Ventas_Cliente ON Hechos_Ventas (cliente_key);
CREATE INDEX IX_Hechos_Ventas_Pedido ON Hechos_Ventas (pedido_key);
GO



--Producto mas vendido
SELECT TOP 3
    p.producto_id,
    p.nombre,
    p.categoria,
    SUM(hv.cantidad) as total_unidades_vendidas,
    SUM(hv.total_linea) as valor_total_ventas
FROM Hechos_Ventas hv
INNER JOIN Dim_Producto p ON hv.producto_key = p.producto_key
GROUP BY p.producto_id, p.nombre, p.categoria
ORDER BY total_unidades_vendidas DESC;
go

--Categoria con mas pruductos
SELECT TOP 3
    categoria,
    COUNT(*) as cantidad_productos
FROM Dim_Producto
WHERE vigente = 1  -- Solo productos vigentes
GROUP BY categoria
ORDER BY cantidad_productos DESC;
go

--Año con mas ventas
SELECT TOP 3
    t.ano,
    SUM(hv.cantidad) as total_unidades_vendidas,
    SUM(hv.total_linea) as valor_total_ventas,
    COUNT(DISTINCT hv.pedido_key) as total_pedidos
FROM Hechos_Ventas hv
INNER JOIN Dim_Tiempo t ON hv.tiempo_key = t.tiempo_key
GROUP BY t.ano
ORDER BY valor_total_ventas DESC;
GO

USE DataMart_Jardineria;  
GO


CREATE OR ALTER PROCEDURE sp_Poblar_Dim_Tiempo
AS
BEGIN
    -- =============================================
    -- DESCRIPCIÓN: Pobla la dimensión tiempo con un rango de fechas
    -- TIPO: Dimensión de soporte (generada)
    -- ESTRATEGIA: Carga completa
    -- =============================================

    -- Definir rango de fechas para generar la dimensión tiempo
    -- Esto cubre desde años históricos hasta futuros para asegurar cobertura
    DECLARE @FechaInicio DATE = '2000-01-01';  
    DECLARE @FechaFin DATE = '2030-12-31';     
    DECLARE @FechaActual DATE = @FechaInicio;  
    
    -- Iterar día por día através del rango de fechas
    WHILE @FechaActual <= @FechaFin
    BEGIN
        -- Verificar si la fecha ya existe en la dimensión para evitar duplicados
        IF NOT EXISTS (SELECT 1 FROM Dim_Tiempo WHERE fecha = @FechaActual)
        BEGIN
            -- Insertar nuevo registro en la dimensión tiempo con todos los atributos derivados
            INSERT INTO Dim_Tiempo (
                fecha,          
                dia,            
                mes,            
                ano,            
                trimestre,      
                nombre_mes,    
                nombre_dia_semana 
            )
            VALUES (
                @FechaActual,                           
                DAY(@FechaActual),                      
                MONTH(@FechaActual),                    
                YEAR(@FechaActual),                     
                DATEPART(QUARTER, @FechaActual),        
                DATENAME(MONTH, @FechaActual),          
                DATENAME(WEEKDAY, @FechaActual)         
            );
        END
        
        -- Avanzar al siguiente día en el ciclo
        SET @FechaActual = DATEADD(DAY, 1, @FechaActual);
    END
    
    PRINT 'Dimensión Tiempo poblada exitosamente.';
END
GO

CREATE OR ALTER PROCEDURE sp_Poblar_Dim_Producto
AS
BEGIN
    -- =============================================
    -- DESCRIPCIÓN: Carga la dimensión producto con manejo de cambios históricos (SCD Tipo 2)
    -- TIPO: Dimensión con SCD Tipo 2
    -- ESTRATEGIA: MERGE para detectar cambios e insertar nuevas versiones
    -- =============================================

    -- Usar MERGE statement para manejar inserciones, actualizaciones y cambios SCD
    MERGE Dim_Producto AS target  -- Tabla destino (Data Mart)
    USING (
        -- Consulta fuente que une producto con categoría para obtener datos transformados
        SELECT 
            p.CodigoProducto as producto_id,    
            p.nombre,                           
            cp.Desc_Categoria as categoria,     
            p.dimensiones,                      
            p.proveedor,                        
            CAST(p.descripcion AS NVARCHAR(MAX)) as descripcion  -- Convertir TEXT a NVARCHAR(MAX)
        FROM Staging_Jardineria.dbo.STG_producto p
        -- Unir con categoría para obtener la descripción en lugar del ID
        JOIN Staging_Jardineria.dbo.STG_Categoria_producto cp 
            ON p.Categoria = cp.Id_Categoria  -- Join por ID de categoría
    ) AS source  -- Datos fuente desde Staging
    -- Condición de match: misma clave natural y registro vigente
    ON target.producto_id = source.producto_id AND target.vigente = 1
    
    -- CUANDO EXISTE EL REGISTRO Y HAY CAMBIOS (SCD Tipo 2)
    -- Aquí detectamos cambios en atributos y aplicamos SCD Tipo 2
    WHEN MATCHED AND (
        target.nombre <> source.nombre OR           -- Cambió el nombre
        target.categoria <> source.categoria OR     -- Cambió la categoría
        ISNULL(target.dimensiones, '') <> ISNULL(source.dimensiones, '') OR -- Cambiaron dimensiones
        ISNULL(target.proveedor, '') <> ISNULL(source.proveedor, '') OR     -- Cambió el proveedor
        ISNULL(CAST(target.descripcion AS NVARCHAR(MAX)), '') <> ISNULL(source.descripcion, '')  -- Cambió la descripción
    )
    -- Actualizar registro existente: marcar como no vigente y establecer fecha fin
    THEN UPDATE SET 
        target.vigente = 0,             -- Marcar registro como histórico
        target.fecha_hasta = GETDATE()  -- Establecer fecha de fin de vigencia
    
    -- CUANDO NO EXISTE EN DESTINO (NUEVO PRODUCTO)
    -- Insertar nuevo registro con datos transformados
    WHEN NOT MATCHED BY TARGET
    THEN INSERT (
        producto_id,    
        nombre,         
        categoria,      
        dimensiones,    
        proveedor,      
        descripcion,    
        fecha_desde,    
        vigente         
    )
    VALUES (
        source.producto_id,     
        source.nombre,          
        source.categoria,       
        source.dimensiones,     
        source.proveedor,       
        source.descripcion,     
        GETDATE(),              
        1                       
    );
    
    PRINT 'Dimensión Producto poblada exitosamente con SCD Tipo 2.';
END
GO

CREATE OR ALTER PROCEDURE sp_Poblar_Dim_Cliente
AS
BEGIN
    -- =============================================
    -- DESCRIPCIÓN: Carga la dimensión cliente con manejo de cambios históricos (SCD Tipo 2)
    -- TIPO: Dimensión con SCD Tipo 2
    -- ESTRATEGIA: MERGE para detectar cambios en datos de clientes
    -- =============================================

    -- Usar MERGE statement para manejar inserciones y actualizaciones SCD
    MERGE Dim_Cliente AS target  -- Tabla destino en Data Mart
    USING (
        -- Consulta fuente desde staging con los datos de clientes
        SELECT 
            ID_cliente as cliente_id,        
            nombre_cliente,                  
            nombre_contacto,                 
            apellido_contacto,               
            telefono,                        
            ciudad,                          
            pais                            
        FROM Staging_Jardineria.dbo.STG_cliente  -- Fuente: staging
    ) AS source  -- Datos transformados desde staging
    -- Condición de match: misma clave natural y registro vigente
    ON target.cliente_id = source.cliente_id AND target.vigente = 1
    
    -- CUANDO EXISTE EL REGISTRO Y HAY CAMBIOS EN ATRIBUTOS (SCD Tipo 2)
    -- Detectar cambios en cualquier campo del cliente
    WHEN MATCHED AND (
        target.nombre_cliente <> source.nombre_cliente OR     
        target.nombre_contacto <> source.nombre_contacto OR   
        target.apellido_contacto <> source.apellido_contacto OR 
        target.telefono <> source.telefono OR                 
        target.ciudad <> source.ciudad OR                     
        target.pais <> source.pais                           
    )
    -- Actualizar registro existente: marcar como histórico (SCD Tipo 2)
    THEN UPDATE SET 
        target.vigente = 0,         -- Marcar registro como no vigente
        target.fecha_hasta = GETDATE()  -- Establecer fecha de fin de vigencia
    
    -- CUANDO NO EXISTE EN DESTINO (NUEVO CLIENTE)
    -- Insertar nuevo registro en la dimensión
    WHEN NOT MATCHED BY TARGET
    THEN INSERT (
        cliente_id,         
        nombre_cliente,     
        nombre_contacto,    
        apellido_contacto,  
        telefono,           
        ciudad,             
        pais,               
        fecha_desde,        
        vigente             
    )
    VALUES (
        source.cliente_id,          
        source.nombre_cliente,      
        source.nombre_contacto,     
        source.apellido_contacto,   
        source.telefono,            
        source.ciudad,              
        source.pais,                
        GETDATE(),                  
        1                           
    );
    
    PRINT 'Dimensión Cliente poblada exitosamente con SCD Tipo 2.';
END
GO

CREATE OR ALTER PROCEDURE sp_Poblar_Dim_Pedido
AS
BEGIN
    -- =============================================
    -- DESCRIPCIÓN: Carga la dimensión pedido con manejo de cambios históricos (SCD Tipo 2)
    -- TIPO: Dimensión con SCD Tipo 2  
    -- ESTRATEGIA: MERGE para detectar cambios en estado y fechas de pedidos
    -- =============================================

    -- Usar MERGE statement para manejar cambios en pedidos
    MERGE Dim_Pedido AS target  -- Tabla destino en Data Mart
    USING (
        -- Consulta fuente desde staging con datos de pedidos
        SELECT 
            ID_pedido as pedido_id,      
            estado,                      
            fecha_esperada,              
            fecha_entrega,               
            CAST(comentarios AS NVARCHAR(MAX)) as comentarios  -- Convertir TEXT a NVARCHAR(MAX)
        FROM Staging_Jardineria.dbo.STG_pedido  -- Fuente: staging
    ) AS source  -- Datos transformados desde staging
    -- Condición de match: misma clave natural y registro vigente
    ON target.pedido_id = source.pedido_id AND target.vigente = 1
    
    -- CUANDO EXISTE EL REGISTRO Y HAY CAMBIOS EN ATRIBUTOS (SCD Tipo 2)
    -- Detectar cambios en estado, fechas o comentarios del pedido
    WHEN MATCHED AND (
        target.estado <> source.estado OR                    
        target.fecha_esperada <> source.fecha_esperada OR    
        target.fecha_entrega <> source.fecha_entrega OR      
        ISNULL(CAST(target.comentarios AS NVARCHAR(MAX)), '') <> ISNULL(source.comentarios, '')  -- Cambió comentarios
    )
    -- Actualizar registro existente: marcar como histórico (SCD Tipo 2)
    THEN UPDATE SET 
        target.vigente = 0,         -- Marcar registro como no vigente
        target.fecha_hasta = GETDATE()  -- Establecer fecha de fin de vigencia
    
    -- CUANDO NO EXISTE EN DESTINO (NUEVO PEDIDO)
    -- Insertar nuevo registro en la dimensión pedido
    WHEN NOT MATCHED BY TARGET
    THEN INSERT (
        pedido_id,          
        estado,             
        fecha_esperada,     
        fecha_entrega,      
        comentarios,        
        fecha_desde,        
        vigente             
    )
    VALUES (
        source.pedido_id,       
        source.estado,          
        source.fecha_esperada,  
        source.fecha_entrega,   
        source.comentarios,     
        GETDATE(),              
        1                       
    );
    
    PRINT 'Dimensión Pedido poblada exitosamente con SCD Tipo 2.';
END
GO

CREATE OR ALTER PROCEDURE sp_Poblar_Hechos_Ventas
AS
BEGIN
    -- =============================================
    -- DESCRIPCIÓN: Carga la tabla de hechos de ventas uniendo todas las dimensiones
    -- TIPO: Tabla de hechos
    -- ESTRATEGIA: Carga incremental con prevención de duplicados
    -- =============================================

    -- Insertar en la tabla de hechos uniendo con todas las dimensiones
    INSERT INTO Hechos_Ventas (
        producto_key,    
        tiempo_key,        
        cliente_key,     
        pedido_key,      
        cantidad,        
        precio_unidad,   
        fecha_carga      
    )
    SELECT 
        -- Obtener claves surrogate desde las dimensiones usando las claves naturales
        dp.producto_key,     
        dt.tiempo_key,       
        dc.cliente_key,      
        dped.pedido_key,     
        dpd.cantidad,        
        dpd.precio_unidad,   
        GETDATE() as fecha_carga  
    FROM Staging_Jardineria.dbo.STG_detalle_pedido dpd  -- Tabla de detalles (hechos en staging)
    
    -- Unir con pedido para obtener información de fecha y cliente
    JOIN Staging_Jardineria.dbo.STG_pedido p 
        ON dpd.ID_pedido = p.ID_pedido  -- Join por ID de pedido
    
    -- Unir con producto staging para obtener código de producto (clave natural)
    JOIN Staging_Jardineria.dbo.STG_producto sp 
        ON dpd.ID_producto = sp.ID_producto
    
    -- Unir con DIM_PRODUCTO para obtener clave surrogate (solo registros vigentes)
    JOIN Dim_Producto dp 
        ON sp.CodigoProducto = dp.producto_id AND dp.vigente = 1
    
    -- Unir con DIM_CLIENTE para obtener clave surrogate (solo registros vigentes)  
    JOIN Dim_Cliente dc 
        ON p.ID_cliente = dc.cliente_id AND dc.vigente = 1
    
    -- Unir con DIM_PEDIDO para obtener clave surrogate (solo registros vigentes)
    JOIN Dim_Pedido dped 
        ON p.ID_pedido = dped.pedido_id AND dped.vigente = 1
    
    -- Unir con DIM_TIEMPO para obtener clave surrogate por fecha de pedido
    JOIN Dim_Tiempo dt 
        ON p.fecha_pedido = dt.fecha
    
    -- Condición para carga incremental: evitar insertar duplicados
    WHERE NOT EXISTS (
        SELECT 1 FROM Hechos_Ventas hv 
        WHERE hv.producto_key = dp.producto_key   -- Mismo producto
        AND hv.pedido_key = dped.pedido_key       -- Mismo pedido
    );
    
    PRINT 'Tabla de Hechos_Ventas poblada exitosamente.';
END
GO

CREATE OR ALTER PROCEDURE sp_Pruebas_Calidad_Datos
AS
BEGIN
    DECLARE @Resultados TABLE (
        Prueba NVARCHAR(100),
        Resultado NVARCHAR(50),
        Detalle NVARCHAR(500),
        Fecha DATETIME DEFAULT GETDATE()
    );

    -- 1. PRUEBA: Integridad Referencial Completa
    INSERT INTO @Resultados (Prueba, Resultado, Detalle)
    SELECT 
        'Integridad Referencial',
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT('Registros huérfanos: ', COUNT(*))
    FROM (
        -- Productos huérfanos en hechos
        SELECT hv.producto_key 
        FROM Hechos_Ventas hv 
        LEFT JOIN Dim_Producto dp ON hv.producto_key = dp.producto_key 
        WHERE dp.producto_key IS NULL
        UNION ALL
        -- Tiempo huérfano
        SELECT hv.tiempo_key 
        FROM Hechos_Ventas hv 
        LEFT JOIN Dim_Tiempo dt ON hv.tiempo_key = dt.tiempo_key 
        WHERE dt.tiempo_key IS NULL
    ) huérfanos;

    -- 2. PRUEBA: Completitud de Datos Críticos
    INSERT INTO @Resultados (Prueba, Resultado, Detalle)
    SELECT 
        'Completitud Datos Cliente',
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT('Clientes sin teléfono: ', COUNT(*))
    FROM Dim_Cliente 
    WHERE vigente = 1 AND (telefono IS NULL OR telefono = '');

    -- 3. PRUEBA: Consistencia de Fechas
    INSERT INTO @Resultados (Prueba, Resultado, Detalle)
    SELECT 
        'Consistencia Fechas Pedidos',
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT('Pedidos con fecha entrega < fecha pedido: ', COUNT(*))
    FROM Hechos_Ventas hv
    JOIN Dim_Pedido dp ON hv.pedido_key = dp.pedido_key
    JOIN Dim_Tiempo dt ON hv.tiempo_key = dt.tiempo_key
    WHERE dp.fecha_entrega < dt.fecha AND dp.fecha_entrega IS NOT NULL;

    -- 4. PRUEBA: Valores Negativos
    INSERT INTO @Resultados (Prueba, Resultado, Detalle)
    SELECT 
        'Valores Positivos en Ventas',
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT('Registros con valores negativos: ', COUNT(*))
    FROM Hechos_Ventas 
    WHERE cantidad < 0 OR precio_unidad < 0;

    -- 5. PRUEBA: Unicidad de Claves
    INSERT INTO @Resultados (Prueba, Resultado, Detalle)
    SELECT 
        'Unicidad Productos Vigentes',
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT('Productos duplicados vigentes: ', COUNT(*))
    FROM (
        SELECT producto_id 
        FROM Dim_Producto 
        WHERE vigente = 1 
        GROUP BY producto_id 
        HAVING COUNT(*) > 1
    ) duplicados;

    -- 6. PRUEBA: Consistencia Categorías
    INSERT INTO @Resultados (Prueba, Resultado, Detalle)
    SELECT 
        'Categorías Válidas',
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT('Categorías desconocidas: ', COUNT(*))
    FROM Dim_Producto 
    WHERE vigente = 1 AND categoria NOT IN ('Plantas', 'Flores', 'Árboles', 'Herramientas', 'Sustratos');

    -- Mostrar resultados
    SELECT * FROM @Resultados;

    -- Resumen ejecutivo
    DECLARE @TotalPruebas INT, @PruebasPass INT;
    SELECT @TotalPruebas = COUNT(*), @PruebasPass = SUM(CASE WHEN Resultado = 'PASS' THEN 1 ELSE 0 END)
    FROM @Resultados;

    PRINT '=== RESUMEN CALIDAD DE DATOS ===';
    PRINT CONCAT('Pruebas ejecutadas: ', @TotalPruebas);
    PRINT CONCAT('Pruebas PASS: ', @PruebasPass);
    PRINT CONCAT('Pruebas FAIL: ', @TotalPruebas - @PruebasPass);
    PRINT CONCAT('Porcentaje éxito: ', ROUND((@PruebasPass * 100.0 / @TotalPruebas), 2), '%');
END
GO
    
CREATE OR ALTER PROCEDURE Ejecutar_ETL_Completo
AS
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        
        PRINT '1. Poblando Dim_Tiempo...';
        EXEC sp_Poblar_Dim_Tiempo;
        
        PRINT '2. Poblando Dim_Producto...';
        EXEC sp_Poblar_Dim_Producto;
        
        PRINT '3. Poblando Dim_Cliente...';
        EXEC sp_Poblar_Dim_Cliente;
        
        PRINT '4. Poblando Dim_Pedido...';
        EXEC sp_Poblar_Dim_Pedido;
        
        PRINT '5. Poblando Hechos_Ventas...';
        EXEC sp_Poblar_Hechos_Ventas;
        
        -- Ejecutar prueba de calidad
        PRINT '6. Ejecutando pruebas de calidad...';
        EXEC sp_Pruebas_Calidad_Datos;
       
        
        COMMIT TRANSACTION;
        PRINT 'ETL y pruebas de calidad completados exitosamente.';
        
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        PRINT 'Error en el ETL: ' + ERROR_MESSAGE();
        THROW;
    END CATCH
END
GO

-- Ejecutar ETL completo

EXEC Ejecutar_ETL_Completo;
GO

-- Validar conteos
SELECT 'Dim_Producto' as Tabla, COUNT(*) as Registros FROM Dim_Producto WHERE vigente = 1
UNION ALL
SELECT 'Dim_Cliente', COUNT(*) FROM Dim_Cliente WHERE vigente = 1
UNION ALL
SELECT 'Dim_Pedido', COUNT(*) FROM Dim_Pedido WHERE vigente = 1
UNION ALL
SELECT 'Hechos_Ventas', COUNT(*) FROM Hechos_Ventas;

-- Validar integridad referencial
SELECT 
    'Hechos sin producto' as Validacion,
    COUNT(*) as Errores
FROM Hechos_Ventas hv
LEFT JOIN Dim_Producto dp ON hv.producto_key = dp.producto_key
WHERE dp.producto_key IS NULL
UNION ALL
SELECT 
    'Hechos sin tiempo',
    COUNT(*)
FROM Hechos_Ventas hv
LEFT JOIN Dim_Tiempo dt ON hv.tiempo_key = dt.tiempo_key
WHERE dt.tiempo_key IS NULL;

-- Backup completo de la Data Mart
BACKUP DATABASE DataMart_Jardineria 
TO DISK = 'C:\Backups\DataMart_Jardineria_Full.bak' 
WITH INIT, FORMAT,
NAME = 'DataMart_Jardineria_Full_Backup',
DESCRIPTION = 'Backup completo del Data Mart de Jardinería',
STATS = 10;
GO
