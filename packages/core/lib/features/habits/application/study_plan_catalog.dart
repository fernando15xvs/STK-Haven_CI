import 'package:core/domain/models/study_plan.dart';

class StudyPlanCatalog {
  const StudyPlanCatalog._();

  // Original STK educational draft; editorial approval is required before release.
  static const List<StudyPlanDefinition> plans = [
    StudyPlanDefinition(
      id:'first_steps_with_god_v1',
      title:'Mis primeros pasos con Dios',
      description:'Introducción de 14 sesiones a la Biblia y las enseñanzas cristianas. Avanza sin obligación diaria.',
      steps:[
        StudyPlanStep(index:0,title:'¿Quién es Dios?',reference:'Salmos 103:8-13',context:'Este salmo de alabanza describe la misericordia y la paciencia de Dios mediante imágenes de cuidado y compasión.',question:'¿Qué cualidades atribuye el salmista a Dios?',application:'Piensa en una forma de mostrar paciencia a alguien hoy.'),
        StudyPlanStep(index:1,title:'Creación y propósito',reference:'Génesis 1:26-31',context:'El relato de la creación presenta a los seres humanos hechos a imagen de Dios y llamados a cuidar lo creado.',question:'¿Qué responsabilidad aparece junto a la dignidad humana?',application:'Identifica una forma de cuidar lo que tienes a tu cargo.'),
        StudyPlanStep(index:2,title:'¿Quién es Jesús?',reference:'Juan 1:1-18',context:'El prólogo de Juan presenta a Jesús como el Verbo y relaciona su llegada con la revelación de Dios.',question:'¿Qué expresiones utiliza Juan para describir al Verbo?',application:'Vuelve a leer el pasaje y anota una pregunta que quieras explorar.'),
        StudyPlanStep(index:3,title:'El amor de Dios',reference:'Juan 3:16-21',context:'En el contexto del diálogo con Nicodemo, el pasaje relaciona el amor de Dios con el envío del Hijo y la respuesta humana.',question:'¿Cómo se relacionan amor, luz y verdad en estos versículos?',application:'Reflexiona sobre una manera concreta de actuar con amor y sinceridad.'),
        StudyPlanStep(index:4,title:'Gracia y salvación',reference:'Efesios 2:1-10',context:'La carta contrasta la antigua forma de vida con la vida recibida por gracia y las buenas obras que resultan de ella.',question:'¿Cómo distingue el pasaje la gracia de las obras?',application:'Piensa en un acto de servicio que puedas realizar sin buscar reconocimiento.'),
        StudyPlanStep(index:5,title:'Aprender a orar',reference:'Mateo 6:5-13',context:'En el Sermón del Monte, Jesús enseña sobre la oración sin buscar aprobación pública y ofrece una oración modelo.',question:'¿Qué peticiones incluye la oración y qué muestran sobre las prioridades del discípulo?',application:'Si lo deseas, usa una de las peticiones como punto de partida para tu oración.'),
        StudyPlanStep(index:6,title:'Confiar en Dios',reference:'Salmos 23',context:'El salmista usa la imagen del pastor para expresar cuidado y confianza, incluso en medio de dificultades.',question:'¿Qué imágenes de cuidado encuentras en el salmo?',application:'Identifica una preocupación que quieras presentar en oración.'),
        StudyPlanStep(index:7,title:'Perdón y regreso',reference:'Lucas 15:11-32',context:'La parábola forma parte de una respuesta de Jesús a críticas sobre recibir a pecadores. Presenta las reacciones de dos hijos y su padre.',question:'¿Cómo responde el padre a cada hijo?',application:'Considera un paso de reconciliación que sea prudente y seguro.'),
        StudyPlanStep(index:8,title:'Amar al prójimo',reference:'Lucas 10:25-37',context:'Jesús responde a una pregunta sobre el prójimo con la historia de un samaritano que ayuda a una persona herida.',question:'¿Qué hace el samaritano y cómo contrasta con los demás?',application:'Elige una ayuda concreta que puedas ofrecer a alguien.'),
        StudyPlanStep(index:9,title:'Fe en la dificultad',reference:'Mateo 14:22-33',context:'El relato presenta a los discípulos en medio de una tormenta y la experiencia de Pedro al acercarse a Jesús.',question:'¿Qué ocurre cuando Pedro siente miedo?',application:'Recuerda que pedir ayuda también puede ser parte de enfrentar una dificultad.'),
        StudyPlanStep(index:10,title:'El Espíritu Santo',reference:'Juan 14:15-27',context:'En el discurso de despedida, Jesús habla del amor, del Consolador y de la paz que deja a sus discípulos.',question:'¿Qué promesas aparecen en el pasaje?',application:'Si lo deseas, ora por comprensión y paz.'),
        StudyPlanStep(index:11,title:'La cruz',reference:'Lucas 23:32-49',context:'Lucas narra la crucifixión y las palabras y reacciones de quienes están presentes.',question:'¿Qué contrastes encuentras entre las reacciones de las personas?',application:'Dedica un momento a reflexionar sobre el significado de la cruz.'),
        StudyPlanStep(index:12,title:'La resurrección',reference:'Juan 20:1-18',context:'Juan relata la visita al sepulcro y el encuentro de María Magdalena con Jesús resucitado.',question:'¿Cómo cambia la comprensión de María durante el relato?',application:'Piensa en qué significa la esperanza dentro del mensaje cristiano.'),
        StudyPlanStep(index:13,title:'Vivir lo aprendido',reference:'Santiago 1:19-27',context:'La carta exhorta a escuchar, actuar de acuerdo con la palabra y cuidar a las personas vulnerables.',question:'¿Qué diferencia establece entre oír y hacer?',application:'Elige una práctica concreta que quieras mantener durante la próxima semana.'),
      ],
    ),

    StudyPlanDefinition(id:'john_full_v1',title:'Conociendo a Jesús',description:'21 capítulos del Evangelio de Juan, a tu ritmo.',steps:[
        StudyPlanStep(index:0,title:'El Verbo y los primeros discípulos',reference:'Juan 1',context:'Juan presenta al Verbo, el testimonio de Juan el Bautista y los primeros seguidores de Jesús.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre el verbo y los primeros discípulos?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:1,title:'Caná y el templo',reference:'Juan 2',context:'En Caná aparece la primera señal narrada por Juan; luego Jesús habla del templo.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre caná y el templo?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:2,title:'Nicodemo y el nuevo nacimiento',reference:'Juan 3',context:'El encuentro con Nicodemo explora el nuevo nacimiento, la fe y la luz.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre nicodemo y el nuevo nacimiento?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:3,title:'La mujer samaritana',reference:'Juan 4',context:'Jesús conversa con una mujer samaritana y habla del agua viva y la adoración.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre la mujer samaritana?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:4,title:'Jesús y la sanidad',reference:'Juan 5',context:'Una sanidad da paso a un diálogo sobre el sábado y la autoridad del Hijo.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre jesús y la sanidad?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:5,title:'El pan de vida',reference:'Juan 6',context:'La multiplicación de los panes precede a la enseñanza de Jesús como pan de vida.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre el pan de vida?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:6,title:'Jesús en la fiesta',reference:'Juan 7',context:'En la fiesta surgen preguntas y desacuerdos sobre la identidad de Jesús.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre jesús en la fiesta?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:7,title:'Luz y verdad',reference:'Juan 8',context:'Jesús habla de la luz, la verdad y la libertad en medio de controversias.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre luz y verdad?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:8,title:'El hombre que recupera la vista',reference:'Juan 9',context:'La sanidad de un hombre ciego provoca preguntas sobre quién puede ver y comprender.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre el hombre que recupera la vista?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:9,title:'El buen pastor',reference:'Juan 10',context:'Jesús usa imágenes del pastor, las ovejas y la puerta para explicar su cuidado.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre el buen pastor?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:10,title:'Lázaro',reference:'Juan 11',context:'El relato de Lázaro presenta el duelo, el encuentro con Jesús y la esperanza de resurrección.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre lázaro?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:11,title:'La entrada en Jerusalén',reference:'Juan 12',context:'La llegada a Jerusalén y la imagen del grano de trigo anticipan la muerte de Jesús.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre la entrada en jerusalén?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:12,title:'Servicio y amor',reference:'Juan 13',context:'Jesús lava los pies de los discípulos y les enseña acerca del servicio y el amor.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre servicio y amor?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:13,title:'El Consolador',reference:'Juan 14',context:'Jesús prepara a los discípulos para su partida y promete el Consolador.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre el consolador?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:14,title:'Permanecer en Cristo',reference:'Juan 15',context:'La imagen de la vid y los pámpanos introduce la enseñanza sobre permanecer y dar fruto.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre permanecer en cristo?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:15,title:'Promesas y despedida',reference:'Juan 16',context:'Jesús habla de dificultades, del Espíritu y de la alegría que espera a sus discípulos.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre promesas y despedida?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:16,title:'Oración de Jesús',reference:'Juan 17',context:'El capítulo recoge una oración de Jesús por sus discípulos y quienes creerán.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre oración de jesús?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:17,title:'Arresto y juicio',reference:'Juan 18',context:'El arresto, las negaciones de Pedro y el juicio ante Pilato forman parte del relato.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre arresto y juicio?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:18,title:'La crucifixión',reference:'Juan 19',context:'Juan narra la crucifixión, la muerte y la sepultura de Jesús.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre la crucifixión?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:19,title:'La resurrección',reference:'Juan 20',context:'Los discípulos encuentran el sepulcro vacío y el relato presenta encuentros con Jesús resucitado.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre la resurrección?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:20,title:'Encuentro y misión',reference:'Juan 21',context:'El encuentro junto al mar incluye una conversación con Pedro sobre amor y cuidado.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre encuentro y misión?',application:'Anota una idea y una pregunta para seguir estudiando.')
      ]),
    StudyPlanDefinition(id:'bible_story_v1',title:'La gran historia de la Biblia',description:'30 lecturas para recorrer la historia bíblica.',steps:[
        StudyPlanStep(index:0,title:'Creación',reference:'Génesis 1',context:'El relato abre con la creación y la afirmación de que lo creado es bueno.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre creación?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:1,title:'La vida humana',reference:'Génesis 2',context:'El relato se concentra en el ser humano, el jardín, el trabajo y la relación.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre la vida humana?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:2,title:'Ruptura y responsabilidad',reference:'Génesis 3',context:'El relato presenta desobediencia, vergüenza y consecuencias; también aparece el cuidado de Dios.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre ruptura y responsabilidad?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:3,title:'Abraham y la promesa',reference:'Génesis 12',context:'Abraham recibe una llamada y una promesa que inicia el recorrido de los patriarcas.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre abraham y la promesa?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:4,title:'Jacob',reference:'Génesis 28',context:'Jacob sale de su hogar y tiene un sueño en Betel.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre jacob?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:5,title:'José y su familia',reference:'Génesis 45',context:'José se da a conocer a sus hermanos después de una larga separación.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre josé y su familia?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:6,title:'Llamamiento de Moisés',reference:'Éxodo 3',context:'Moisés recibe una misión en el encuentro de la zarza ardiente.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre llamamiento de moisés?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:7,title:'Liberación',reference:'Éxodo 14',context:'Israel atraviesa el mar en el relato de la salida de Egipto.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre liberación?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:8,title:'El pacto',reference:'Éxodo 20',context:'Los mandamientos forman parte del pacto y orientan la vida de la comunidad.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre el pacto?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:9,title:'Amar a Dios',reference:'Deuteronomio 6',context:'Moisés exhorta a amar a Dios y transmitir sus enseñanzas.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre amar a dios?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:10,title:'Llegada a la tierra',reference:'Josué 1',context:'Josué recibe ánimo y responsabilidad al comenzar su liderazgo.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre llegada a la tierra?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:11,title:'Rut',reference:'Rut 1',context:'Rut y Noemí regresan a Belén en una historia de lealtad y vulnerabilidad.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre rut?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:12,title:'David',reference:'1 Samuel 16',context:'Samuel visita la familia de Isaí y unge a David.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre david?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:13,title:'Sabiduría',reference:'Proverbios 3',context:'Los proverbios relacionan sabiduría, confianza y decisiones concretas.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre sabiduría?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:14,title:'El templo',reference:'1 Reyes 8',context:'Salomón dedica el templo y ora por el pueblo.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre el templo?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:15,title:'La voz profética',reference:'Amós 5',context:'Amós denuncia la injusticia y el culto separado de la rectitud.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre la voz profética?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:16,title:'Esperanza',reference:'Isaías 55',context:'Isaías invita a buscar a Dios y expresa esperanza mediante imágenes de abundancia.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre esperanza?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:17,title:'Nuevo pacto',reference:'Jeremías 31',context:'Jeremías anuncia restauración y un pacto escrito en el corazón.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre nuevo pacto?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:18,title:'Exilio',reference:'Daniel 1',context:'Daniel y sus compañeros viven en la corte de Babilonia.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre exilio?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:19,title:'Regreso',reference:'Esdras 1',context:'El edicto de Ciro abre el relato del regreso y la reconstrucción.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre regreso?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:20,title:'Nacimiento de Jesús',reference:'Lucas 2',context:'Lucas narra el nacimiento de Jesús y las reacciones de quienes reciben la noticia.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre nacimiento de jesús?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:21,title:'El Reino',reference:'Mateo 5',context:'El Sermón del Monte comienza con bienaventuranzas y enseñanzas sobre la vida del discípulo.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre el reino?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:22,title:'El prójimo',reference:'Lucas 10',context:'El diálogo sobre la vida eterna incluye la parábola del buen samaritano.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre el prójimo?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:23,title:'Misericordia',reference:'Lucas 15',context:'Tres parábolas presentan lo perdido, lo encontrado y la alegría del regreso.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre misericordia?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:24,title:'La cruz',reference:'Lucas 23',context:'Lucas relata el juicio y la crucifixión de Jesús.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre la cruz?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:25,title:'Resurrección',reference:'Juan 20',context:'Juan presenta el sepulcro vacío y los encuentros con Jesús resucitado.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre resurrección?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:26,title:'La comunidad',reference:'Hechos 2',context:'Hechos narra Pentecostés y describe la vida de la comunidad creyente.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre la comunidad?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:27,title:'Gracia',reference:'Efesios 2',context:'Efesios relaciona la gracia con una vida renovada y la reconciliación.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre gracia?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:28,title:'Amor',reference:'1 Corintios 13',context:'Pablo describe el amor en una carta dirigida a una comunidad con conflictos.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre amor?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:29,title:'Esperanza final',reference:'Apocalipsis 21',context:'Las visiones de Apocalipsis cierran con la imagen de una creación renovada.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre esperanza final?',application:'Anota una idea y una pregunta para seguir estudiando.')
      ]),
    StudyPlanDefinition(id:'faith_in_life_v1',title:'Aprendiendo a vivir la fe',description:'14 sesiones de aplicación cotidiana.',steps:[
        StudyPlanStep(index:0,title:'Orar',reference:'Mateo 6:5-13',context:'Jesús distingue la oración de la búsqueda de reconocimiento y ofrece una oración modelo.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre orar?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:1,title:'Amar',reference:'1 Corintios 13',context:'La carta describe el amor mediante actitudes concretas, no solo sentimientos.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre amar?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:2,title:'Escuchar',reference:'Santiago 1:19-27',context:'Santiago relaciona escuchar, hablar con prudencia y actuar según lo aprendido.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre escuchar?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:3,title:'Perdonar',reference:'Efesios 4:25-32',context:'La carta invita a abandonar el engaño y la amargura y a tratar a otros con bondad.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre perdonar?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:4,title:'Servir',reference:'Juan 13:1-17',context:'Jesús lava los pies de sus discípulos como ejemplo de servicio.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre servir?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:5,title:'Confiar',reference:'Salmos 23',context:'El salmo expresa confianza mediante la imagen del pastor y del cuidado.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre confiar?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:6,title:'Pedir sabiduría',reference:'Santiago 1:5-8',context:'Santiago invita a pedir sabiduría en medio de las pruebas.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre pedir sabiduría?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:7,title:'Ser generoso',reference:'2 Corintios 9:6-11',context:'Pablo escribe sobre generosidad voluntaria y cuidado de otras personas.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre ser generoso?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:8,title:'Vivir con humildad',reference:'Filipenses 2:1-11',context:'La carta exhorta a considerar a otros y presenta la humildad de Cristo.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre vivir con humildad?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:9,title:'Cuidar al prójimo',reference:'Lucas 10:25-37',context:'La parábola destaca la ayuda concreta a una persona herida.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre cuidar al prójimo?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:10,title:'Hablar con verdad',reference:'Efesios 4:15-16',context:'Efesios relaciona la verdad, el amor y el crecimiento de la comunidad.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre hablar con verdad?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:11,title:'Practicar la paz',reference:'Romanos 12:9-21',context:'Romanos reúne exhortaciones de hospitalidad, paciencia y convivencia pacífica.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre practicar la paz?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:12,title:'Dar gracias',reference:'Salmos 100',context:'El salmo invita a la alabanza y a reconocer la bondad de Dios.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre dar gracias?',application:'Anota una idea y una pregunta para seguir estudiando.'),
        StudyPlanStep(index:13,title:'Perseverar',reference:'Hebreos 12:1-3',context:'Hebreos usa la imagen de una carrera para alentar la perseverancia.',question:'¿Qué sucede en este pasaje y qué enseñanza puedes identificar sobre perseverar?',application:'Anota una idea y una pregunta para seguir estudiando.')
      ]),
    StudyPlanDefinition(
      id: 'john_7_sessions',
      title: 'Evangelio de Juan · 7 sesiones',
      description:
          'Un recorrido breve por siete capítulos. El plan guarda referencias, no copia el texto bíblico.',
      steps: [
        StudyPlanStep(index: 0, title: 'El comienzo', reference: 'Juan 1'),
        StudyPlanStep(index: 1, title: 'Nuevo nacimiento', reference: 'Juan 3'),
        StudyPlanStep(index: 2, title: 'Pan de vida', reference: 'Juan 6'),
        StudyPlanStep(index: 3, title: 'El buen pastor', reference: 'Juan 10'),
        StudyPlanStep(index: 4, title: 'Servicio y amor', reference: 'Juan 13'),
        StudyPlanStep(index: 5, title: 'Permanecer', reference: 'Juan 15'),
        StudyPlanStep(index: 6, title: 'Cierre y propósito', reference: 'Juan 20'),
      ],
    ),
    StudyPlanDefinition(
      id: 'psalms_7_sessions',
      title: 'Salmos · 7 sesiones',
      description: 'Siete lecturas seleccionadas para reflexión personal.',
      steps: [
        StudyPlanStep(index: 0, title: 'Camino', reference: 'Salmos 1'),
        StudyPlanStep(index: 1, title: 'Confianza', reference: 'Salmos 23'),
        StudyPlanStep(index: 2, title: 'Espera', reference: 'Salmos 27'),
        StudyPlanStep(index: 3, title: 'Refugio', reference: 'Salmos 46'),
        StudyPlanStep(index: 4, title: 'Gratitud', reference: 'Salmos 100'),
        StudyPlanStep(index: 5, title: 'Ayuda', reference: 'Salmos 121'),
        StudyPlanStep(index: 6, title: 'Examen personal', reference: 'Salmos 139'),
      ],
    ),
    StudyPlanDefinition(
      id: 'proverbs_7_sessions',
      title: 'Proverbios · 7 sesiones',
      description: 'Siete capítulos enfocados en sabiduría y decisiones.',
      steps: [
        StudyPlanStep(index: 0, title: 'Sabiduría', reference: 'Proverbios 1'),
        StudyPlanStep(index: 1, title: 'Confianza', reference: 'Proverbios 3'),
        StudyPlanStep(index: 2, title: 'Palabras', reference: 'Proverbios 12'),
        StudyPlanStep(index: 3, title: 'Disciplina', reference: 'Proverbios 13'),
        StudyPlanStep(index: 4, title: 'Decisiones', reference: 'Proverbios 16'),
        StudyPlanStep(index: 5, title: 'Amistad', reference: 'Proverbios 17'),
        StudyPlanStep(index: 6, title: 'Carácter', reference: 'Proverbios 31'),
      ],
    ),
  ];

  static String customId(String book,int first,int last){
    if(book.trim().isEmpty||book.length>80||first<1||last<first||last>150)throw ArgumentError('Rango de capítulos inválido');
    return 'custom:${Uri.encodeComponent(book.trim())}:$first:$last';
  }
  static StudyPlanDefinition? _custom(String id){
    final parts=id.split(':');if(parts.length!=4||parts.first!='custom')return null;
    try{
      final book=Uri.decodeComponent(parts[1]),first=int.parse(parts[2]),last=int.parse(parts[3]);
      if(customId(book,first,last)!=id)return null;
      return StudyPlanDefinition(id:id,title:'$book · capítulos $first–$last',description:'Tu recorrido personalizado de lectura.',steps:[for(var n=first;n<=last;n++)StudyPlanStep(index:n-first,title:'Capítulo $n',reference:'$book $n',question:'¿Qué idea quieres recordar de este capítulo?')]);
    }catch(_){return null;}
  }
  static StudyPlanDefinition? byId(String id) {
    if(id.startsWith('custom:'))return _custom(id);
    for (final plan in plans) {
      if (plan.id == id) return plan;
    }
    return null;
  }
}
