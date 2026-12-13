/** Ocorrência SOS de exemplo (a mesma do canvas de design). */

import { plantonista, sosAtivo } from "./exemplo";

export const ocorrencia = {
  peregrina: sosAtivo.peregrina,
  primeiroNome: sosAtivo.primeiroNome,
  iniciais: "AR",
  haQuantoTempo: sosAtivo.haQuantoTempo,
  apertouAs: sosAtivo.hora,
  onde: sosAtivo.onde,
  trecho: "Paraibuna → Redenção da Serra",
  responsavel: { nome: plantonista.nome, desde: "14:35" },
  celular: { exibido: "(12) 99123-4567", tel: "+5512991234567" },
  documentoMascarado: "•••.456.789-••",
  modo: "A pé",
  saida: "saiu de Mogi em 16/11",
  carimbos: "4 de 9, até Paraibuna",
  ultimaPosicao: {
    hora: "14:38",
    meio: "por SMS",
    precisao: "±12 m",
    coordenadas: "-23.3861, -45.6625",
  },
  sinais: [
    { texto: "Bateria 38%", icone: "bateria" as const },
    { texto: "Só SMS, sem internet" },
    { texto: "Parada há 6 min" },
    { texto: "Acesso de carro 250 m atrás" },
  ],
  contato: {
    nome: "Marcos Ribeiro (irmão)",
    primeiroNome: "Marcos",
    exibido: "(12) 99876-5432",
    tel: "+5512998765432",
    recebeuSmsAs: "14:32",
  },
  saude: [
    { rotulo: "Sangue", valor: "O+" },
    { rotulo: "Alergia", valor: "Dipirona" },
    { rotulo: "Remédios", valor: "Nenhum informado" },
  ],
  linhaDoTempo: [
    {
      hora: sosAtivo.hora,
      titulo: "Ana segurou o SOS por 3 s",
      detalhe: "No app, sem internet",
      tipo: "sos" as const,
    },
    {
      hora: sosAtivo.hora,
      titulo: "SMS com a posição foi para o Marcos e para a associação",
      detalhe: "Chegou aqui às 14:33",
    },
    {
      hora: "14:35",
      titulo: "Carla Mendes assumiu a ocorrência",
      detalhe: "Ligou para a Ana às 14:36: caixa postal",
    },
    {
      hora: "14:38",
      titulo: "Nova posição por SMS",
      detalhe: "40 m da anterior, ainda na rota",
    },
  ],
  proximoPasso: {
    titulo: "Ligar de novo para a Ana",
    detalhe: "Sem resposta até 14:45: acione o 193 com as coordenadas",
  },
  anotacao: "14:36 Caixa postal. Ligo de novo às 14:41 e aviso o Marcos.",
};

/** Números de emergência do Brasil. */
export const emergencias = [
  { numero: "193", nome: "Bombeiros" },
  { numero: "192", nome: "SAMU" },
  { numero: "190", nome: "Polícia" },
];
